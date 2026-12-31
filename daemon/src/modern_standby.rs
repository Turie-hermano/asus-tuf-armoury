//! Modern Standby (suspender-e-hibernar): aplicação com backup root-owned,
//! manifesto/timestamp, preservação de arquivos pré-existentes e restauração.

use crate::now_epoch;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};

pub const MODERN_STANDBY_MARKER: &str = "# managed by asustuf-helper modern-standby";

pub fn sleep_text(delay_min: u64) -> String {
    format!(
        "{MODERN_STANDBY_MARKER}\n[Sleep]\nAllowSuspendThenHibernate=yes\nHibernateDelaySec={delay_min}min\n"
    )
}

pub fn logind_text() -> String {
    format!(
        "{MODERN_STANDBY_MARKER}\n[Login]\nHandleLidSwitch=suspend-then-hibernate\nHandleLidSwitchDocked=ignore\nHandleSuspendKey=suspend-then-hibernate\n"
    )
}

fn sleep_path(etc_root: &Path) -> PathBuf {
    etc_root.join("systemd/sleep.conf.d/10-asustuf-modern-standby.conf")
}

fn logind_path(etc_root: &Path) -> PathBuf {
    etc_root.join("systemd/logind.conf.d/10-asustuf-modern-standby.conf")
}

fn entries(etc_root: &Path, delay: u64) -> [(&'static str, PathBuf, String); 2] {
    [
        ("sleep", sleep_path(etc_root), sleep_text(delay)),
        ("logind", logind_path(etc_root), logind_text()),
    ]
}

fn backup_base(state_root: &Path) -> PathBuf {
    state_root.join("backups/modern-standby")
}

pub fn backup_manifest_path(state_root: &Path) -> PathBuf {
    backup_base(state_root).join("manifest.json")
}

fn backup_file_path(state_root: &Path, key: &str) -> PathBuf {
    backup_base(state_root).join("files").join(format!("{key}.conf"))
}

fn sha256_bytes(data: &[u8]) -> String {
    let mut h = Sha256::new();
    h.update(data);
    format!("{:x}", h.finalize())
}

fn write_atomic_bytes(path: &Path, data: &[u8], mode: u32) -> Result<(), String> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| format!("criar {}: {e}", parent.display()))?;
    }
    let name = path
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("arquivo");
    let tmp = path.with_file_name(format!(".{name}.tmp-{}", std::process::id()));
    fs::write(&tmp, data).map_err(|e| format!("gravar {}: {e}", tmp.display()))?;
    let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(mode));
    fs::rename(&tmp, path).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("renomear {} -> {}: {e}", tmp.display(), path.display())
    })
}

fn load_manifest(state_root: &Path) -> Option<Value> {
    let p = backup_manifest_path(state_root);
    fs::read_to_string(p)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
}

fn manifest_entry_ok(manifest: &Value, key: &str, path: &Path) -> Result<(), String> {
    let entry = manifest
        .get("entries")
        .and_then(|e| e.get(key))
        .ok_or_else(|| format!("manifesto sem entrada para {key}"))?;
    let expected = entry
        .get("written_sha256")
        .and_then(|v| v.as_str())
        .ok_or_else(|| format!("manifesto sem hash para {key}"))?;
    let meta = fs::symlink_metadata(path)
        .map_err(|e| format!("arquivo gerenciado {} ausente/ilegível: {e}", path.display()))?;
    if !meta.file_type().is_file() {
        return Err(format!("{} não é arquivo regular", path.display()));
    }
    let data = fs::read(path).map_err(|e| format!("ler {}: {e}", path.display()))?;
    let actual = sha256_bytes(&data);
    if actual != expected {
        return Err(format!(
            "{} foi alterado por terceiros depois do helper; recusando sobrescrever/apagar",
            path.display()
        ));
    }
    Ok(())
}

/// Aplica os drop-ins com backup prévio. Aborta antes de qualquer escrita em
/// /etc se o backup/manifesto falhar ou se um arquivo gerenciado tiver sido
/// modificado por terceiros.
pub fn apply(etc_root: &Path, state_root: &Path, delay_min: u64, model: &str) -> Result<Value, String> {
    let items = entries(etc_root, delay_min);
    let base = backup_base(state_root);
    let mpath = backup_manifest_path(state_root);

    if let Some(mut manifest) = load_manifest(state_root) {
        for (key, path, _new_content) in &items {
            manifest_entry_ok(&manifest, key, path)?;
        }
        let old_delay = manifest.get("delay_min").and_then(|v| v.as_u64()).unwrap_or(0);
        let entries_match = items.iter().all(|(key, _, new_content)| {
            manifest
                .get("entries")
                .and_then(|e| e.get(*key))
                .and_then(|e| e.get("written_sha256"))
                .and_then(|v| v.as_str())
                == Some(sha256_bytes(new_content.as_bytes()).as_str())
        });
        if old_delay == delay_min && entries_match {
            return Ok(json!({
                "ok": true,
                "changed": false,
                "idempotent": true,
                "delay_min": delay_min,
                "backup_dir": base.to_string_lossy(),
                "manifest": mpath.to_string_lossy(),
                "files": items.iter().map(|(_, p, _)| p.to_string_lossy().to_string()).collect::<Vec<_>>(),
            }));
        }
        // Atualiza somente a config gerada; backup original é preservado.
        for (key, path, new_content) in &items {
            write_atomic_bytes(path, new_content.as_bytes(), 0o644)?;
            if let Some(entry) = manifest
                .get_mut("entries")
                .and_then(|e| e.get_mut(*key))
                .and_then(|e| e.as_object_mut())
            {
                entry.insert(
                    "written_sha256".into(),
                    json!(sha256_bytes(new_content.as_bytes())),
                );
            }
        }
        if let Some(obj) = manifest.as_object_mut() {
            obj.insert("delay_min".into(), json!(delay_min));
            obj.insert("updated_timestamp".into(), json!(now_epoch()));
        }
        let text = serde_json::to_string_pretty(&manifest).map_err(|e| e.to_string())? + "\n";
        write_atomic_bytes(&mpath, text.as_bytes(), 0o600)?;
        return Ok(json!({
            "ok": true,
            "changed": true,
            "idempotent": false,
            "delay_min": delay_min,
            "backup_dir": base.to_string_lossy(),
            "manifest": mpath.to_string_lossy(),
            "files": items.iter().map(|(_, p, _)| p.to_string_lossy().to_string()).collect::<Vec<_>>(),
        }));
    }

    // Sem manifesto: primeira ativação. Captura o estado original ANTES de
    // tocar em qualquer arquivo de /etc.
    let mut manifest_entries = serde_json::Map::new();
    let mut originals: Vec<(String, PathBuf, Option<(Vec<u8>, u32)>)> = Vec::new();
    for (key, path, _new_content) in &items {
        match fs::symlink_metadata(path) {
            Ok(meta) => {
                if !meta.file_type().is_file() {
                    return Err(format!("{} existe e não é arquivo regular; recusando sobrescrever", path.display()));
                }
                let data = fs::read(path).map_err(|e| format!("ler {}: {e}", path.display()))?;
                let text = String::from_utf8_lossy(&data);
                if text.contains(MODERN_STANDBY_MARKER) {
                    // Arquivo legado gerado por versão anterior do helper: não
                    // é configuração do usuário; ao desativar deve ser removido.
                    originals.push((key.to_string(), path.clone(), None));
                    manifest_entries.insert(
                        key.to_string(),
                        json!({
                            "path": path.to_string_lossy(),
                            "existed": false,
                            "legacy_managed": true,
                            "written_sha256": sha256_bytes(_new_content.as_bytes()),
                        }),
                    );
                } else {
                    let mode = meta.permissions().mode() & 0o777;
                    originals.push((key.to_string(), path.clone(), Some((data.clone(), mode))));
                    manifest_entries.insert(
                        key.to_string(),
                        json!({
                            "path": path.to_string_lossy(),
                            "existed": true,
                            "backup_file": format!("files/{key}.conf"),
                            "original_sha256": sha256_bytes(&data),
                            "original_mode": mode,
                            "written_sha256": sha256_bytes(_new_content.as_bytes()),
                        }),
                    );
                }
            }
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                originals.push((key.to_string(), path.clone(), None));
                manifest_entries.insert(
                    key.to_string(),
                    json!({
                        "path": path.to_string_lossy(),
                        "existed": false,
                        "written_sha256": sha256_bytes(_new_content.as_bytes()),
                    }),
                );
            }
            Err(e) => return Err(format!("verificar {}: {e}", path.display())),
        }
    }

    // 1) Backup físico dos originais (se houver). Falha aqui aborta antes de /etc.
    fs::create_dir_all(base.join("files"))
        .map_err(|e| format!("criar backup {}: {e}", base.display()))?;
    let _ = fs::set_permissions(&base, fs::Permissions::from_mode(0o700));
    let _ = fs::set_permissions(base.join("files"), fs::Permissions::from_mode(0o700));
    for (key, _path, original) in &originals {
        if let Some((data, _mode)) = original {
            let bpath = backup_file_path(state_root, key);
            fs::write(&bpath, data)
                .map_err(|e| format!("gravar backup {}: {e}", bpath.display()))?;
            let _ = fs::set_permissions(&bpath, fs::Permissions::from_mode(0o600));
        }
    }

    let manifest = json!({
        "schema": 1,
        "timestamp": now_epoch(),
        "model": model,
        "delay_min": delay_min,
        "entries": manifest_entries,
    });
    let mtext = serde_json::to_string_pretty(&manifest).map_err(|e| e.to_string())? + "\n";
    write_atomic_bytes(&mpath, mtext.as_bytes(), 0o600)
        .map_err(|e| format!("gravar manifesto {}: {e}", mpath.display()))?;

    // 2) Só agora escreve os drop-ins em /etc.
    let mut written: Vec<String> = Vec::new();
    for (key, path, new_content) in &items {
        if let Err(e) = write_atomic_bytes(path, new_content.as_bytes(), 0o644) {
            // Rollback best-effort do que já foi escrito e do manifesto.
            for (k, p, _) in &items {
                if written.iter().any(|w| w == *k) {
                    let orig = originals.iter().find(|(ok, _, _)| ok == k);
                    if let Some((_, _, Some((data, mode)))) = orig {
                        let _ = write_atomic_bytes(p, data, *mode);
                    } else {
                        let _ = fs::remove_file(p);
                    }
                }
            }
            let _ = fs::remove_file(&mpath);
            return Err(e);
        }
        written.push(key.to_string());
    }
    Ok(json!({
        "ok": true,
        "changed": true,
        "idempotent": false,
        "delay_min": delay_min,
        "backup_dir": base.to_string_lossy(),
        "manifest": mpath.to_string_lossy(),
        "files": items.iter().map(|(_, p, _)| p.to_string_lossy().to_string()).collect::<Vec<_>>(),
    }))
}

/// Desativa: restaura arquivos pré-existentes do backup ou remove somente os
/// arquivos gerados pelo helper. Recusa tudo antes de mutar se algum arquivo
/// gerenciado tiver sido alterado por terceiros.
pub fn restore(etc_root: &Path, state_root: &Path) -> Result<Value, String> {
    let items = entries(etc_root, 60);
    let base = backup_base(state_root);
    let mpath = backup_manifest_path(state_root);
    let Some(manifest) = load_manifest(state_root) else {
        // Modo legado (sem manifesto): remove apenas drop-ins com marcador do
        // helper; nunca toca arquivo do usuário sem o marcador.
        let mut removed = Vec::new();
        let mut preserved = Vec::new();
        for (_, path, _) in &items {
            if let Ok(text) = fs::read_to_string(path) {
                if text.contains(MODERN_STANDBY_MARKER) {
                    fs::remove_file(path).map_err(|e| format!("remover {}: {e}", path.display()))?;
                    removed.push(path.to_string_lossy().to_string());
                } else {
                    preserved.push(path.to_string_lossy().to_string());
                }
            }
        }
        return Ok(json!({
            "ok": true,
            "enabled": false,
            "legacy": true,
            "removed": removed,
            "restored": [],
            "preserved_foreign": preserved,
        }));
    };

    // Validação completa antes de qualquer mutação.
    let mut conflicts: Vec<String> = Vec::new();
    let mut plan: Vec<(&'static str, PathBuf, Option<(Vec<u8>, u32)>)> = Vec::new();
    for (key, path, _) in &items {
        match manifest_entry_ok(&manifest, key, path) {
            Ok(()) => {}
            Err(e) => {
                conflicts.push(e);
                continue;
            }
        }
        let entry = manifest.get("entries").and_then(|e| e.get(*key));
        let existed = entry
            .and_then(|e| e.get("existed"))
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        if existed {
            let bpath = backup_file_path(state_root, key);
            let data = fs::read(&bpath)
                .map_err(|e| format!("backup ausente/ilegível {}: {e}", bpath.display()))?;
            let mode = entry
                .and_then(|e| e.get("original_mode"))
                .and_then(|v| v.as_u64())
                .unwrap_or(0o644) as u32;
            // confere integridade do backup
            let expected = entry
                .and_then(|e| e.get("original_sha256"))
                .and_then(|v| v.as_str())
                .unwrap_or("");
            if !expected.is_empty() && sha256_bytes(&data) != expected {
                conflicts.push(format!("backup de {key} corrompido"));
                continue;
            }
            plan.push((key, path.clone(), Some((data, mode))));
        } else {
            plan.push((key, path.clone(), None));
        }
    }
    if !conflicts.is_empty() {
        return Err(format!(
            "restauração recusada sem alterar arquivos: {}",
            conflicts.join("; ")
        ));
    }

    let mut removed = Vec::new();
    let mut restored = Vec::new();
    for (_key, path, original) in plan {
        match original {
            Some((data, mode)) => {
                write_atomic_bytes(&path, &data, mode)?;
                restored.push(path.to_string_lossy().to_string());
            }
            None => {
                match fs::remove_file(&path) {
                    Ok(()) => removed.push(path.to_string_lossy().to_string()),
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                    Err(e) => return Err(format!("remover {}: {e}", path.display())),
                }
            }
        }
    }
    let _ = fs::remove_file(&mpath);
    let _ = fs::remove_dir_all(base.join("files"));
    let _ = fs::remove_dir(&base);
    Ok(json!({
        "ok": true,
        "enabled": false,
        "legacy": false,
        "removed": removed,
        "restored": restored,
        "backup_dir": base.to_string_lossy(),
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_root(tag: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "asustuf-ms-test-{tag}-{}-{}",
            std::process::id(),
            now_epoch()
        ));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        d
    }

    #[test]
    fn backup_restore_preserva_arquivo_do_usuario() {
        let root = temp_root("user");
        let etc = root.join("etc");
        let state = root.join("state");
        let sp = sleep_path(&etc);
        let lp = logind_path(&etc);
        fs::create_dir_all(sp.parent().unwrap()).unwrap();
        fs::create_dir_all(lp.parent().unwrap()).unwrap();
        fs::write(&sp, "# config do usuario\n[Sleep]\nAllowSuspend=yes\n").unwrap();
        fs::set_permissions(&sp, fs::Permissions::from_mode(0o600)).unwrap();
        // logind pré-existente do usuário
        fs::write(&lp, "# logind do usuario\n[Login]\nHandleLidSwitch=ignore\n").unwrap();

        let out = apply(&etc, &state, 60, "FX507VV").unwrap();
        assert_eq!(out["changed"], true);
        assert!(backup_manifest_path(&state).is_file());
        let manifest: Value =
            serde_json::from_str(&fs::read_to_string(backup_manifest_path(&state)).unwrap()).unwrap();
        assert!(manifest["timestamp"].as_u64().unwrap() > 0);
        assert_eq!(manifest["model"], "FX507VV");
        assert!(fs::read_to_string(&sp).unwrap().contains("HibernateDelaySec=60min"));
        assert!(fs::read_to_string(&lp).unwrap().contains("suspend-then-hibernate"));
        // backup físico guardou o conteúdo original
        let b = backup_file_path(&state, "sleep");
        assert!(fs::read_to_string(&b).unwrap().contains("config do usuario"));

        // idempotente: não reescreve nem cria novo backup
        let ts = manifest["timestamp"].as_u64().unwrap();
        let out2 = apply(&etc, &state, 60, "FX507VV").unwrap();
        assert_eq!(out2["idempotent"], true);
        assert_eq!(out2["changed"], false);
        let manifest2: Value =
            serde_json::from_str(&fs::read_to_string(backup_manifest_path(&state)).unwrap()).unwrap();
        assert_eq!(manifest2["timestamp"].as_u64().unwrap(), ts);

        // disable restaura conteúdo e permissão originais
        let dis = restore(&etc, &state).unwrap();
        assert_eq!(dis["enabled"], false);
        assert_eq!(dis["restored"].as_array().unwrap().len(), 2);
        assert_eq!(
            fs::read_to_string(&sp).unwrap(),
            "# config do usuario\n[Sleep]\nAllowSuspend=yes\n"
        );
        assert_eq!(fs::metadata(&sp).unwrap().permissions().mode() & 0o777, 0o600);
        assert_eq!(
            fs::read_to_string(&lp).unwrap(),
            "# logind do usuario\n[Login]\nHandleLidSwitch=ignore\n"
        );
        assert!(!backup_manifest_path(&state).exists());
        // segundo disable é idempotente e preserva o arquivo do usuário
        let dis2 = restore(&etc, &state).unwrap();
        assert_eq!(dis2["ok"], true);
        assert!(fs::read_to_string(&sp).unwrap().contains("config do usuario"));
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn sem_arquivo_previo_disable_remove_dropins() {
        let root = temp_root("clean");
        let etc = root.join("etc");
        let state = root.join("state");
        apply(&etc, &state, 60, "FX507VV").unwrap();
        assert!(sleep_path(&etc).is_file());
        assert!(logind_path(&etc).is_file());
        let dis = restore(&etc, &state).unwrap();
        assert_eq!(dis["removed"].as_array().unwrap().len(), 2);
        assert!(!sleep_path(&etc).exists());
        assert!(!logind_path(&etc).exists());
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn arquivo_alterado_por_terceiro_recusa_sobrescrever_e_restaurar() {
        let root = temp_root("tamper");
        let etc = root.join("etc");
        let state = root.join("state");
        apply(&etc, &state, 60, "FX507VV").unwrap();
        let sp = sleep_path(&etc);
        fs::write(&sp, "# editado por terceiro\n").unwrap();
        let err = apply(&etc, &state, 120, "FX507VV").unwrap_err();
        assert!(err.contains("alterado por terceiros"), "{err}");
        assert_eq!(fs::read_to_string(&sp).unwrap(), "# editado por terceiro\n");
        let err2 = restore(&etc, &state).unwrap_err();
        assert!(err2.contains("restauração recusada"), "{err2}");
        // arquivo do logind (não alterado) também não foi apagado na falha
        assert!(logind_path(&etc).is_file());
        assert_eq!(fs::read_to_string(&sp).unwrap(), "# editado por terceiro\n");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn falha_de_backup_aborta_antes_de_escrever() {
        let root = temp_root("backupfail");
        let etc = root.join("etc");
        let sp = sleep_path(&etc);
        fs::create_dir_all(sp.parent().unwrap()).unwrap();
        fs::write(&sp, "original\n").unwrap();
        // state_root é um arquivo: create_dir_all do backup falha
        let state = root.join("state-file");
        fs::write(&state, "not a dir").unwrap();
        let err = apply(&etc, &state, 60, "FX507VV").unwrap_err();
        assert!(err.contains("criar backup"), "{err}");
        assert_eq!(fs::read_to_string(&sp).unwrap(), "original\n");
        assert!(!logind_path(&etc).exists());
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn atualizar_atraso_mantem_backup_original() {
        let root = temp_root("delay");
        let etc = root.join("etc");
        let state = root.join("state");
        let sp = sleep_path(&etc);
        fs::create_dir_all(sp.parent().unwrap()).unwrap();
        fs::write(&sp, "user sleep\n").unwrap();
        apply(&etc, &state, 60, "FX507VV").unwrap();
        let out = apply(&etc, &state, 90, "FX507VV").unwrap();
        assert_eq!(out["changed"], true);
        assert_eq!(out["idempotent"], false);
        assert!(fs::read_to_string(&sp).unwrap().contains("HibernateDelaySec=90min"));
        restore(&etc, &state).unwrap();
        assert_eq!(fs::read_to_string(&sp).unwrap(), "user sleep\n");
        let _ = fs::remove_dir_all(&root);
    }
}
