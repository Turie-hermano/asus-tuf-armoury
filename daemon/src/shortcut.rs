//! Atalho da Tecla AC (Launch 3) para abrir o TUF Control.
//!
//! O helper grava o atalho no usuário gráfico REAL (identificado pela sessão,
//! nunca por `$HOME` quando root), cria um arquivo `.desktop` de comando em
//! `~/.local/share/applications`, desativa apenas `toggle_rog` do ROG Control
//! Center no `kglobalshortcutsrc` (sem apagar o grupo) e guarda backup completo
//! + manifesto root-owned em `/var/lib/asustuf/backups/shortcut-<timestamp>/`.
//! O disable restaura o valor anterior do ROG (ou o padrão conhecido), define
//! `_launch=none` e restaura/remove apenas o `.desktop` criado pelo helper.
//!
//! Toda a lógica de arquivos é testável com um home/backup temporário, sem root
//! e sem tocar no host real. A reinicialização do serviço do usuário fica em
//! uma função separada, chamada somente pelo helper após a gravação.

use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::env;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

pub const SHORTCUT_DESKTOP_ID: &str = "asustuf-control.desktop";
pub const SHORTCUT_SECTION: &str = "asustuf-control.desktop";
/// Grupo de serviços usado pelo kglobalacceld 6.8+ (KDE Plasma 6.8+).
/// O cabeçalho correspondente no arquivo é `[services][asustuf-control.desktop]`.
pub const SHORTCUT_SERVICES_SECTION: &str = "services][asustuf-control.desktop";
pub const ROG_SECTION: &str = "org.opengamingcollective.rog-control-center";
pub const ROG_FRIENDLY_LINE: &str = "_k_friendly_name=ROG Control Center";
pub const ROG_DEFAULT_LINE: &str =
    "toggle_rog=Launch (3),Launch (3),Open/Close ROG Control Center";
pub const TUF_LAUNCH_ENABLED: &str = "_launch=Launch (3)";
pub const TUF_LAUNCH_DISABLED: &str = "_launch=none";
pub const SHORTCUT_KEY: &str = "Launch (3)";
/// Qt::Key_Launch3 (sem modificadores), usado apenas no fallback do reload
/// ao vivo quando não há uma tecla ROG existente de onde derivar o código.
pub const LAUNCH3_KEY_CODE: i32 = 0x010000a5;
pub const DESKTOP_EXEC: &str = "/usr/local/bin/asustuf-control";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DesktopUser {
    pub name: String,
    pub uid: u32,
    pub gid: u32,
    pub home: PathBuf,
    pub runtime_dir: Option<PathBuf>,
}

pub fn desktop_entry_text() -> String {
    format!(
        "[Desktop Entry]\nType=Application\nExec={DESKTOP_EXEC}\nName=TUF Control\nNoDisplay=true\nStartupNotify=false\nX-KDE-GlobalAccel-CommandShortcut=true\n"
    )
}

pub fn default_backup_root() -> PathBuf {
    PathBuf::from("/var/lib/asustuf/backups")
}

fn sha256_hex(data: &[u8]) -> String {
    let mut h = Sha256::new();
    h.update(data);
    format!("{:x}", h.finalize())
}

fn now_nanos() -> u128 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0)
}

fn parse_passwd_by_uid(uid: u32) -> Option<(String, u32, PathBuf)> {
    let text = fs::read_to_string("/etc/passwd").ok()?;
    for line in text.lines() {
        let f: Vec<&str> = line.split(':').collect();
        if f.len() < 7 {
            continue;
        }
        if let Ok(u) = f[2].parse::<u32>() {
            if u == uid {
                let gid = f[3].parse::<u32>().unwrap_or(u);
                return Some((f[0].to_string(), gid, PathBuf::from(f[5])));
            }
        }
    }
    None
}

fn current_euid() -> Option<u32> {
    let status = fs::read_to_string("/proc/self/status").ok()?;
    status
        .lines()
        .find(|l| l.starts_with("Uid:"))
        .and_then(|l| l.split_whitespace().nth(1))
        .and_then(|v| v.parse::<u32>().ok())
}

fn proc_real_uid(pid: u32) -> Option<u32> {
    let status = fs::read_to_string(format!("/proc/{pid}/status")).ok()?;
    status
        .lines()
        .find(|l| l.starts_with("Uid:"))
        .and_then(|l| l.split_whitespace().nth(1))
        .and_then(|v| v.parse::<u32>().ok())
}

fn proc_comm(pid: u32) -> Option<String> {
    fs::read_to_string(format!("/proc/{pid}/comm"))
        .ok()
        .map(|s| s.trim().to_string())
}

fn proc_runtime_dir(pid: u32) -> Option<PathBuf> {
    let bytes = fs::read(format!("/proc/{pid}/environ")).ok()?;
    for entry in bytes.split(|b| *b == 0) {
        if let Some(rest) = entry.strip_prefix(b"XDG_RUNTIME_DIR=") {
            if !rest.is_empty() {
                if let Ok(s) = std::str::from_utf8(rest) {
                    let p = PathBuf::from(s);
                    if p.is_dir() {
                        return Some(p);
                    }
                }
            }
        }
    }
    None
}

fn is_root_home(home: &Path) -> bool {
    let norm = fs::canonicalize(home).unwrap_or_else(|_| home.to_path_buf());
    norm == Path::new("/root") || norm.starts_with("/root/")
}

fn fixture_home() -> Option<PathBuf> {
    let val = env::var("ASUSTUF_HOME").ok()?;
    if val.is_empty() {
        return None;
    }
    let p = PathBuf::from(val);
    if p.is_dir() {
        Some(p)
    } else {
        None
    }
}

fn user_from_passwd_uid(uid: u32, runtime_dir: Option<PathBuf>) -> Option<DesktopUser> {
    let (name, gid, home) = parse_passwd_by_uid(uid)?;
    if is_root_home(&home) || !home.is_dir() {
        return None;
    }
    Some(DesktopUser {
        name,
        uid,
        gid,
        home,
        runtime_dir,
    })
}

fn graphical_session_user() -> Option<DesktopUser> {
    let mut pids: Vec<u32> = fs::read_dir("/proc")
        .ok()?
        .filter_map(|e| e.ok())
        .filter_map(|e| e.file_name().to_string_lossy().parse::<u32>().ok())
        .collect();
    pids.sort_unstable();
    for wanted in [
        ["kwin_wayland", "kwin_x11"],
        ["plasmashell", "ksmserver"],
    ] {
        for pid in &pids {
            let Some(comm) = proc_comm(*pid) else { continue };
            if !wanted.iter().any(|w| *w == comm) {
                continue;
            }
            let Some(uid) = proc_real_uid(*pid) else { continue };
            if uid == 0 {
                continue;
            }
            if let Some(user) = user_from_passwd_uid(uid, proc_runtime_dir(*pid)) {
                return Some(user);
            }
        }
    }
    None
}

/// Resolve o usuário gráfico real. Em fixtures, `ASUSTUF_HOME` injeta um home
/// falso (nunca `/root`). No host, prioriza a sessão gráfica (kwin/plasmashell)
/// e, se o processo não for root, o próprio usuário efetivo — nunca `$HOME`
/// cego quando root.
pub fn resolve_desktop_user() -> Result<DesktopUser, String> {
    if let Some(home) = fixture_home() {
        if is_root_home(&home) {
            return Err("home de fixture inválido: /root não é permitido".into());
        }
        let md = fs::metadata(&home).map_err(|e| format!("home de fixture inacessível: {e}"))?;
        let mut uid = md.uid();
        let mut gid = md.gid();
        if let Ok(v) = env::var("ASUSTUF_UID") {
            if let Ok(n) = v.parse::<u32>() {
                uid = n;
            }
        }
        if let Ok(v) = env::var("ASUSTUF_GID") {
            if let Ok(n) = v.parse::<u32>() {
                gid = n;
            }
        }
        let passwd = parse_passwd_by_uid(uid);
        let name = passwd
            .as_ref()
            .map(|(n, _, _)| n.clone())
            .or_else(|| env::var("ASUSTUF_USER").ok().filter(|s| !s.is_empty()))
            .unwrap_or_else(|| "fixture".to_string());
        if let Some((_, pgid, _)) = passwd {
            if gid == 0 {
                gid = pgid;
            }
        }
        return Ok(DesktopUser {
            name,
            uid,
            gid,
            home,
            runtime_dir: None,
        });
    }

    if let Some(user) = graphical_session_user() {
        return Ok(user);
    }

    if let Some(uid) = current_euid() {
        if uid != 0 {
            let (name, gid, home) = parse_passwd_by_uid(uid)
                .ok_or_else(|| format!("usuário efetivo {uid} não encontrado em /etc/passwd"))?;
            if home.is_dir() && !is_root_home(&home) {
                return Ok(DesktopUser {
                    name,
                    uid,
                    gid,
                    home,
                    runtime_dir: None,
                });
            }
        }
    }

    Err(
        "não foi possível identificar o usuário gráfico real pela sessão (kwin_wayland/plasmashell); nenhum arquivo foi alterado"
            .into(),
    )
}

fn first_field(value: &str) -> String {
    value.split(',').next().unwrap_or("").trim().to_string()
}

fn shortcut_active(first: &str) -> bool {
    let v = first.trim();
    !v.is_empty()
        && !v.eq_ignore_ascii_case("none")
        && !v.eq_ignore_ascii_case("default")
}

fn section_name(line: &str) -> Option<String> {
    let t = line.trim();
    if t.starts_with('[') && t.ends_with(']') && t.len() >= 2 {
        Some(t[1..t.len() - 1].trim().to_string())
    } else {
        None
    }
}

fn is_rog_section(name: &str) -> bool {
    name.contains("rog-control-center")
}

fn is_service_tuf_section(name: &str) -> bool {
    name == SHORTCUT_SERVICES_SECTION
}

fn is_legacy_tuf_section(name: &str) -> bool {
    name == SHORTCUT_SECTION
}

fn is_tuf_section(name: &str) -> bool {
    is_service_tuf_section(name)
        || is_legacy_tuf_section(name)
        || name.contains("asustuf-control")
        || name.contains("tuf-control")
        || name.contains("TufControl")
}

#[derive(Default)]
struct ParsedState {
    rog_raw: String,
    rog_section: Option<String>,
    tuf_raw: String,
    tuf_section_found: bool,
}

fn parse_state_text(text: &str) -> ParsedState {
    let mut out = ParsedState::default();
    let mut section = String::new();
    for line in text.lines() {
        let t = line.trim();
        if let Some(name) = section_name(t) {
            section = name;
            if is_rog_section(&section) && out.rog_section.is_none() {
                out.rog_section = Some(section.clone());
            }
            if is_tuf_section(&section) {
                out.tuf_section_found = true;
            }
            continue;
        }
        if is_rog_section(&section) {
            if let Some(v) = t.strip_prefix("toggle_rog=") {
                let first = first_field(v);
                if !first.is_empty() {
                    out.rog_raw = first;
                }
            }
        }
        if is_tuf_section(&section) {
            if let Some(v) = t.strip_prefix("_launch=") {
                let first = first_field(v);
                if shortcut_active(&first) {
                    out.tuf_raw = first;
                } else if out.tuf_raw.is_empty() {
                    out.tuf_raw = first;
                }
            }
        }
    }
    out
}

fn same_home(a: &Path, b: &Path) -> bool {
    let ca = fs::canonicalize(a).unwrap_or_else(|_| a.to_path_buf());
    let cb = fs::canonicalize(b).unwrap_or_else(|_| b.to_path_buf());
    ca == cb
}

/// Estado do atalho para um home específico (sem tocar no sistema).
pub fn shortcut_state_at(home: &Path) -> Value {
    let config = home.join(".config/kglobalshortcutsrc");
    let desktop = home.join(".local/share/applications").join(SHORTCUT_DESKTOP_ID);
    let text = fs::read_to_string(&config).unwrap_or_default();
    let parsed = parse_state_text(&text);
    let tuf_active = shortcut_active(&parsed.tuf_raw);
    let rog_active = shortcut_active(&parsed.rog_raw);
    let owner = if tuf_active {
        "tuf-control"
    } else if rog_active {
        "rog-control-center"
    } else {
        "nenhum"
    };
    let both = tuf_active && rog_active;
    let warning = if both {
        Value::String(
            "Ambos os atalhos estão ativos para a Tecla AC (Launch 3): TUF Control e ROG Control Center. Desative um deles para evitar conflito."
                .into(),
        )
    } else {
        Value::Null
    };
    json!({
        "ok": true,
        "available": true,
        "enabled": tuf_active,
        "owner": owner,
        "shortcut": SHORTCUT_KEY,
        "rog_shortcut": parsed.rog_raw,
        "tuf_shortcut": if tuf_active { parsed.tuf_raw.clone() } else { String::new() },
        "tuf_launch": parsed.tuf_raw,
        "both_active": both,
        "warning": warning,
        "path": config.to_string_lossy(),
        "desktop_file": desktop.to_string_lossy(),
        "desktop_exists": desktop.is_file(),
        "rog_section_present": parsed.rog_section.is_some(),
        "tuf_section_present": parsed.tuf_section_found,
    })
}

fn set_key_in_matching_section(
    text: &str,
    matcher: fn(&str) -> bool,
    section_name_if_create: &str,
    key: &str,
    new_line: &str,
    friendly: Option<&str>,
) -> String {
    let mut lines: Vec<String> = if text.is_empty() {
        Vec::new()
    } else {
        text.split('\n').map(|l| l.trim_end_matches('\r').to_string()).collect()
    };

    let header_prefix = format!("{key}=");
    let mut found: Option<(usize, usize)> = None;
    let mut i = 0usize;
    while i < lines.len() {
        if let Some(name) = section_name(&lines[i]) {
            if matcher(&name) {
                let start = i;
                let mut end = i + 1;
                while end < lines.len() && section_name(&lines[end]).is_none() {
                    end += 1;
                }
                found = Some((start, end));
                break;
            }
        }
        i += 1;
    }

    if let Some((start, end)) = found {
        if let Some(fl) = friendly {
            let has_friendly = lines[start + 1..end]
                .iter()
                .any(|l| l.trim_start().starts_with("_k_friendly_name="));
            if !has_friendly {
                lines.insert(start + 1, fl.to_string());
                return set_key_in_matching_section(
                    &lines.join("\n"),
                    matcher,
                    section_name_if_create,
                    key,
                    new_line,
                    None,
                );
            }
        }
        let mut key_idx: Vec<usize> = Vec::new();
        for (idx, line) in lines.iter().enumerate().take(end).skip(start + 1) {
            if line.trim_start().starts_with(&header_prefix) {
                key_idx.push(idx);
            }
        }
        if let Some(&first_idx) = key_idx.first() {
            lines[first_idx] = new_line.to_string();
            for &extra in key_idx.iter().skip(1).rev() {
                lines.remove(extra);
            }
        } else {
            let mut insert_at = end;
            while insert_at > start + 1 && lines[insert_at - 1].trim().is_empty() {
                insert_at -= 1;
            }
            lines.insert(insert_at, new_line.to_string());
        }
        return lines.join("\n");
    }

    // Seção não existia: cria somente quando pedido explicitamente.
    if section_name_if_create.is_empty() {
        return text.to_string();
    }
    if !lines.is_empty() && lines.last().map(|l| l.is_empty()).unwrap_or(false) {
        lines.pop();
    }
    if !lines.is_empty() {
        lines.push(String::new());
    }
    lines.push(format!("[{section_name_if_create}]"));
    if let Some(fl) = friendly {
        lines.push(fl.to_string());
    }
    lines.push(new_line.to_string());
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

fn remove_section_exact(text: &str, section_exact: &str) -> String {
    if text.is_empty() {
        return String::new();
    }
    let lines: Vec<String> = text
        .split('\n')
        .map(|l| l.trim_end_matches('\r').to_string())
        .collect();
    let mut out: Vec<String> = Vec::new();
    let mut skipping = false;
    for line in lines {
        if let Some(name) = section_name(&line) {
            if name == section_exact {
                skipping = true;
                continue;
            }
            skipping = false;
            out.push(line);
        } else if !skipping {
            out.push(line);
        }
    }
    while out.len() >= 2 && out.last().map(|l| l.is_empty()).unwrap_or(false) && out[out.len() - 2].is_empty() {
        out.pop();
    }
    out.join("\n")
}

fn rog_disabled_line(existing: Option<&str>) -> String {
    let default_friendly = "Open/Close ROG Control Center";
    if let Some(line) = existing {
        let value = line.trim().strip_prefix("toggle_rog=").unwrap_or(line.trim());
        let parts: Vec<&str> = value.splitn(3, ',').collect();
        if parts.len() >= 3 {
            return format!("toggle_rog=none,{},{}", parts[1].trim(), parts[2].trim());
        }
        if parts.len() == 2 {
            return format!("toggle_rog=none,{},{}", parts[1].trim(), default_friendly);
        }
        let single = parts[0].trim();
        if shortcut_active(single) {
            return format!("toggle_rog=none,{single},{default_friendly}");
        }
    }
    format!("toggle_rog=none,Launch (3),{default_friendly}")
}

fn section_has_key(text: &str, matcher: fn(&str) -> bool, key: &str) -> Option<String> {
    let mut section = String::new();
    let prefix = format!("{key}=");
    for line in text.lines() {
        let t = line.trim();
        if let Some(name) = section_name(t) {
            section = name;
            continue;
        }
        if matcher(&section) {
            if let Some(v) = t.strip_prefix(&prefix) {
                return Some(format!("{key}={v}"));
            }
        }
    }
    None
}

fn validate_home(home: &Path) -> Result<(), String> {
    if is_root_home(home) {
        return Err("recusando escrever em /root; usuário gráfico real não identificado".into());
    }
    if !home.is_dir() {
        return Err(format!("home do usuário não existe: {}", home.display()));
    }
    Ok(())
}

fn ensure_user_dir(path: &Path, uid: u32, gid: u32) -> Result<(), String> {
    // Coleta os diretórios que ainda não existem para criá-los já com o dono
    // correto, sem alterar donos de diretórios pré-existentes do usuário.
    let mut missing: Vec<PathBuf> = Vec::new();
    let mut cur = path.to_path_buf();
    while !cur.exists() {
        missing.push(cur.clone());
        match cur.parent() {
            Some(p) if p != cur => cur = p.to_path_buf(),
            _ => break,
        }
    }
    fs::create_dir_all(path).map_err(|e| format!("criar {}: {e}", path.display()))?;
    for d in missing.into_iter().rev() {
        let _ = fs::set_permissions(&d, fs::Permissions::from_mode(0o755));
        set_owner_if_needed(&d, uid, gid)?;
    }
    Ok(())
}

fn set_owner_if_needed(path: &Path, uid: u32, gid: u32) -> Result<(), String> {
    let md = fs::metadata(path).map_err(|e| format!("stat {}: {e}", path.display()))?;
    if md.uid() == uid && md.gid() == gid {
        return Ok(());
    }
    std::os::unix::fs::chown(path, Some(uid), Some(gid))
        .map_err(|e| format!("chown {} para {uid}:{gid}: {e}", path.display()))
}

fn write_user_file(
    path: &Path,
    data: &[u8],
    uid: u32,
    gid: u32,
    default_mode: u32,
) -> Result<(), String> {
    if let Ok(md) = fs::symlink_metadata(path) {
        if md.file_type().is_symlink() {
            return Err(format!("{} é um link simbólico; recusando escrever", path.display()));
        }
    }
    let existed = path.exists();
    let mode = if existed {
        fs::metadata(path)
            .map(|m| m.permissions().mode() & 0o7777)
            .unwrap_or(default_mode)
    } else {
        default_mode
    };
    if let Some(parent) = path.parent() {
        ensure_user_dir(parent, uid, gid)?;
    }
    let name = path
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("arquivo");
    let mut tmp = path.with_file_name(format!(".{name}.tmp-{}", std::process::id()));
    let mut counter = 0u32;
    let mut file = loop {
        match OpenOptions::new().write(true).create_new(true).open(&tmp) {
            Ok(f) => break f,
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists && counter < 20 => {
                counter += 1;
                tmp = path.with_file_name(format!(
                    ".{name}.tmp-{}-{counter}",
                    std::process::id()
                ));
            }
            Err(e) => return Err(format!("criar temporário {}: {e}", tmp.display())),
        }
    };
    let write_res = (|| -> Result<(), String> {
        file.write_all(data)
            .map_err(|e| format!("gravar {}: {e}", tmp.display()))?;
        file.sync_all().ok();
        drop(file);
        fs::set_permissions(&tmp, fs::Permissions::from_mode(mode))
            .map_err(|e| format!("permissões {}: {e}", tmp.display()))?;
        set_owner_if_needed(&tmp, uid, gid)?;
        fs::rename(&tmp, path)
            .map_err(|e| format!("renomear {} -> {}: {e}", tmp.display(), path.display()))?;
        Ok(())
    })();
    if write_res.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    write_res
}

fn create_backup(
    home: &Path,
    uid: u32,
    gid: u32,
    user: &str,
    backup_root: &Path,
    config_path: &Path,
    desktop_path: &Path,
    previous_rog_line: Option<&str>,
    rog_section_present: bool,
    config_text: &str,
) -> Result<(PathBuf, Value), String> {
    if !backup_root.exists() {
        fs::create_dir_all(backup_root)
            .map_err(|e| format!("criar backup root {}: {e}", backup_root.display()))?;
        let _ = fs::set_permissions(backup_root, fs::Permissions::from_mode(0o700));
    }
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let nanos = now_nanos();
    let mut dir = backup_root.join(format!("shortcut-{secs}"));
    let mut suffix = 1u32;
    while dir.exists() {
        suffix += 1;
        dir = backup_root.join(format!("shortcut-{secs}-{suffix}"));
    }
    fs::create_dir_all(&dir).map_err(|e| format!("criar backup {}: {e}", dir.display()))?;
    let _ = fs::set_permissions(&dir, fs::Permissions::from_mode(0o700));

    let config_bytes = fs::read(config_path).ok();
    let config_existed = config_bytes.is_some();
    let config_mode = fs::metadata(config_path)
        .map(|m| m.permissions().mode() & 0o7777)
        .unwrap_or(0o600);
    if let Some(ref bytes) = config_bytes {
        let bp = dir.join("kglobalshortcutsrc");
        fs::write(&bp, bytes).map_err(|e| format!("gravar backup {}: {e}", bp.display()))?;
        let _ = fs::set_permissions(&bp, fs::Permissions::from_mode(0o600));
    }

    let desktop_bytes = fs::read(desktop_path).ok();
    let desktop_existed = desktop_bytes.is_some();
    let desktop_mode = fs::metadata(desktop_path)
        .map(|m| m.permissions().mode() & 0o7777)
        .unwrap_or(0o644);
    if let Some(ref bytes) = desktop_bytes {
        let bp = dir.join("desktop-entry");
        fs::write(&bp, bytes).map_err(|e| format!("gravar backup {}: {e}", bp.display()))?;
        let _ = fs::set_permissions(&bp, fs::Permissions::from_mode(0o600));
    }

    let manifest = json!({
        "version": 1,
        "timestamp": secs,
        "timestamp_epoch": secs,
        "timestamp_nanos": nanos,
        "home": home.to_string_lossy(),
        "uid": uid,
        "gid": gid,
        "user": user,
        "kglobalshortcutsrc": config_path.to_string_lossy(),
        "kglobalshortcutsrc_existed": config_existed,
        "kglobalshortcutsrc_backup": if config_existed { Value::String("kglobalshortcutsrc".into()) } else { Value::Null },
        "kglobalshortcutsrc_mode": config_mode,
        "kglobalshortcutsrc_sha256": sha256_hex(config_text.as_bytes()),
        "desktop_file": desktop_path.to_string_lossy(),
        "desktop_file_existed": desktop_existed,
        "desktop_file_backup": if desktop_existed { Value::String("desktop-entry".into()) } else { Value::Null },
        "desktop_file_mode": desktop_mode,
        "previous_rog_line": previous_rog_line,
        "rog_section_present": rog_section_present,
    });
    let mp = dir.join("manifest.json");
    fs::write(&mp, serde_json::to_vec_pretty(&manifest).unwrap_or_default())
        .map_err(|e| format!("gravar manifesto {}: {e}", mp.display()))?;
    let _ = fs::set_permissions(&mp, fs::Permissions::from_mode(0o600));
    Ok((dir, manifest))
}

fn find_latest_manifest(home: &Path, backup_root: &Path) -> Option<(PathBuf, Value)> {
    let rd = fs::read_dir(backup_root).ok()?;
    let mut best: Option<(u128, u64, PathBuf, Value)> = None;
    for entry in rd.flatten() {
        let path = entry.path();
        if !path.is_dir() {
            continue;
        }
        let name = entry.file_name().to_string_lossy().to_string();
        if !name.starts_with("shortcut-") {
            continue;
        }
        let mp = path.join("manifest.json");
        let Ok(raw) = fs::read_to_string(&mp) else { continue };
        let Ok(manifest) = serde_json::from_str::<Value>(&raw) else { continue };
        let Some(h) = manifest.get("home").and_then(|v| v.as_str()) else { continue };
        if !same_home(Path::new(h), home) {
            continue;
        }
        let nanos = manifest
            .get("timestamp_nanos")
            .and_then(|v| v.as_u64())
            .unwrap_or(0) as u128;
        let epoch = manifest
            .get("timestamp_epoch")
            .and_then(|v| v.as_u64())
            .unwrap_or(0);
        let candidate = (nanos, epoch, path.clone(), manifest);
        let replace = match &best {
            None => true,
            Some((bn, be, bp, _)) => {
                candidate.0 > *bn
                    || (candidate.0 == *bn
                        && (candidate.1 > *be
                            || (candidate.1 == *be && candidate.2 > *bp)))
            }
        };
        if replace {
            best = Some(candidate);
        }
    }
    best.map(|(_, _, p, m)| (p, m))
}

/// Ativa o atalho gravando no home do usuário real com backup prévio.
pub fn enable_at(
    home: &Path,
    uid: u32,
    gid: u32,
    user: &str,
    backup_root: &Path,
) -> Result<Value, String> {
    validate_home(home)?;
    let config = home.join(".config/kglobalshortcutsrc");
    let desktop = home.join(".local/share/applications").join(SHORTCUT_DESKTOP_ID);
    let current = fs::read_to_string(&config).unwrap_or_default();
    let parsed = parse_state_text(&current);
    let tuf_active = shortcut_active(&parsed.tuf_raw);
    let rog_active = shortcut_active(&parsed.rog_raw);
    let desired_desktop = desktop_entry_text();
    let desktop_matches = fs::read_to_string(&desktop)
        .map(|s| s == desired_desktop)
        .unwrap_or(false);

    if tuf_active && parsed.tuf_raw == SHORTCUT_KEY && !rog_active {
        // Idempotente: não cria um segundo backup que sobrescreveria o valor
        // original do ROG; apenas garante o arquivo de comando.
        let mut changed = false;
        if !desktop_matches {
            write_user_file(&desktop, desired_desktop.as_bytes(), uid, gid, 0o644)?;
            changed = true;
        }
        let latest = find_latest_manifest(home, backup_root).map(|(p, _)| p);
        return Ok(json!({
            "ok": true,
            "enabled": true,
            "changed": changed,
            "idempotent": !changed,
            "backup_dir": latest.as_ref().map(|p| p.to_string_lossy().to_string()),
            "manifest": latest.as_ref().map(|p| p.join("manifest.json").to_string_lossy().to_string()),
            "desktop_file": desktop.to_string_lossy(),
        }));
    }

    let previous_rog_line = section_has_key(&current, is_rog_section, "toggle_rog");
    let rog_section_present = parsed.rog_section.is_some();
    let (backup_dir, _manifest) = create_backup(
        home,
        uid,
        gid,
        user,
        backup_root,
        &config,
        &desktop,
        previous_rog_line.as_deref(),
        rog_section_present,
        &current,
    )?;

    let mut text = current.clone();
    if rog_section_present {
        let disabled_line = rog_disabled_line(previous_rog_line.as_deref());
        text = set_key_in_matching_section(
            &text,
            is_rog_section,
            "",
            "toggle_rog",
            &disabled_line,
            None,
        );
    }
    // Remove o grupo legado (formato antigo) para não deixar resíduo que o
    // kglobalacceld 6.8+ migraria/apagaria; o formato novo usa [services].
    text = remove_section_exact(&text, SHORTCUT_SECTION);
    text = set_key_in_matching_section(
        &text,
        is_service_tuf_section,
        SHORTCUT_SERVICES_SECTION,
        "_launch",
        TUF_LAUNCH_ENABLED,
        None,
    );

    write_user_file(&config, text.as_bytes(), uid, gid, 0o600)?;
    write_user_file(&desktop, desired_desktop.as_bytes(), uid, gid, 0o644)?;

    Ok(json!({
        "ok": true,
        "enabled": true,
        "changed": true,
        "idempotent": false,
        "backup_dir": backup_dir.to_string_lossy(),
        "manifest": backup_dir.join("manifest.json").to_string_lossy(),
        "desktop_file": desktop.to_string_lossy(),
        "previous_rog_line": previous_rog_line,
    }))
}

/// Desativa o atalho: restaura o ROG (valor do backup ou padrão), define
/// `_launch=none` e restaura/remove apenas o `.desktop` criado pelo helper.
pub fn disable_at(
    home: &Path,
    uid: u32,
    gid: u32,
    backup_root: &Path,
) -> Result<Value, String> {
    validate_home(home)?;
    let config = home.join(".config/kglobalshortcutsrc");
    let desktop = home.join(".local/share/applications").join(SHORTCUT_DESKTOP_ID);
    let current = fs::read_to_string(&config).unwrap_or_default();
    let latest = find_latest_manifest(home, backup_root);

    let mut restore_desktop: Option<(Vec<u8>, u32)> = None;
    let mut remove_desktop = false;
    let mut previous_rog_line: Option<String> = None;
    let mut rog_section_present = false;
    let mut backup_dir: Option<PathBuf> = None;

    if let Some((dir, manifest)) = latest {
        backup_dir = Some(dir.clone());
        previous_rog_line = manifest
            .get("previous_rog_line")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());
        rog_section_present = manifest
            .get("rog_section_present")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let desktop_existed = manifest
            .get("desktop_file_existed")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        if desktop_existed {
            let bak_name = manifest
                .get("desktop_file_backup")
                .and_then(|v| v.as_str())
                .unwrap_or("desktop-entry");
            let bp = dir.join(bak_name);
            let bytes = fs::read(&bp).map_err(|e| {
                format!(
                    "backup do arquivo de comando ausente/corrompido {}: {e}",
                    bp.display()
                )
            })?;
            let mode = manifest
                .get("desktop_file_mode")
                .and_then(|v| v.as_u64())
                .unwrap_or(0o644) as u32;
            restore_desktop = Some((bytes, mode));
        } else {
            remove_desktop = true;
        }
    }

    let normalize_rog_line = |raw: &str| -> String {
        if raw.trim_start().starts_with("toggle_rog=") {
            raw.to_string()
        } else {
            format!("toggle_rog={raw}")
        }
    };

    let mut text: String;
    let restored_rog_report: String;
    if backup_dir.is_some() {
        // Há backup: restaura exatamente o que existia antes do enable.
        if let Some(prev) = previous_rog_line.clone() {
            let line = normalize_rog_line(&prev);
            text = set_key_in_matching_section(
                &current,
                is_rog_section,
                ROG_SECTION,
                "toggle_rog",
                &line,
                Some(ROG_FRIENDLY_LINE),
            );
            restored_rog_report = line;
        } else if rog_section_present {
            // O grupo ROG existia, mas sem toggle_rog: restaurar o padrão é
            // seguro porque o grupo já fazia parte do arquivo original.
            let line = ROG_DEFAULT_LINE.to_string();
            text = set_key_in_matching_section(
                &current,
                is_rog_section,
                ROG_SECTION,
                "toggle_rog",
                &line,
                Some(ROG_FRIENDLY_LINE),
            );
            restored_rog_report = line;
        } else {
            // O grupo/atalho ROG não existia originalmente: nunca criar nem
            // ativar o ROG no disable. Se uma seção ROG já existir no arquivo
            // atual, apenas garante que ela fique inativa (none).
            let none_line = rog_disabled_line(None);
            text = set_key_in_matching_section(
                &current,
                is_rog_section,
                "",
                "toggle_rog",
                &none_line,
                None,
            );
            restored_rog_report = if parse_state_text(&text).rog_section.is_some() {
                none_line
            } else {
                String::new()
            };
        }
    } else {
        // Sem backup: não há como saber o valor anterior. Nunca cria uma seção
        // ROG nova; se o grupo já existir, preserva o valor atual (inclusive
        // none/customizado) e só completa o padrão quando a chave faltava.
        let parsed_current = parse_state_text(&current);
        if parsed_current.rog_section.is_some() {
            if let Some(existing) = section_has_key(&current, is_rog_section, "toggle_rog") {
                text = current.clone();
                restored_rog_report = normalize_rog_line(&existing);
            } else {
                let line = ROG_DEFAULT_LINE.to_string();
                text = set_key_in_matching_section(
                    &current,
                    is_rog_section,
                    "",
                    "toggle_rog",
                    &line,
                    None,
                );
                restored_rog_report = line;
            }
        } else {
            text = current.clone();
            restored_rog_report = String::new();
        }
    }

    // Formato novo (services) recebe _launch=none; se houver grupo legado,
    // também é neutralizado sem recriá-lo quando ausente.
    text = set_key_in_matching_section(
        &text,
        is_service_tuf_section,
        SHORTCUT_SERVICES_SECTION,
        "_launch",
        TUF_LAUNCH_DISABLED,
        None,
    );
    text = set_key_in_matching_section(
        &text,
        is_legacy_tuf_section,
        "",
        "_launch",
        TUF_LAUNCH_DISABLED,
        None,
    );

    let mut changed = false;
    if text != current {
        write_user_file(&config, text.as_bytes(), uid, gid, 0o600)?;
        changed = true;
    } else if config.exists() {
        set_owner_if_needed(&config, uid, gid)?;
    }

    let mut desktop_action = "none";
    if let Some((bytes, mode)) = restore_desktop {
        let cur = fs::read(&desktop).ok();
        if cur.as_deref() != Some(bytes.as_slice()) {
            write_user_file(&desktop, &bytes, uid, gid, mode)?;
            // Restaura exatamente o modo original do arquivo pré-existente.
            let _ = fs::set_permissions(&desktop, fs::Permissions::from_mode(mode));
            set_owner_if_needed(&desktop, uid, gid)?;
            changed = true;
        }
        desktop_action = "restored";
    } else if remove_desktop {
        if let Ok(cur) = fs::read_to_string(&desktop) {
            if cur == desktop_entry_text() {
                fs::remove_file(&desktop)
                    .map_err(|e| format!("remover {}: {e}", desktop.display()))?;
                desktop_action = "removed";
                changed = true;
            } else {
                desktop_action = "kept_modified";
            }
        }
    } else if let Ok(cur) = fs::read_to_string(&desktop) {
        // Sem backup: só remove se for exatamente o comando gerado pelo helper.
        if cur == desktop_entry_text() {
            fs::remove_file(&desktop).map_err(|e| format!("remover {}: {e}", desktop.display()))?;
            desktop_action = "removed";
            changed = true;
        }
    }

    Ok(json!({
        "ok": true,
        "enabled": false,
        "changed": changed,
        "idempotent": !changed,
        "restored_rog": restored_rog_report,
        "desktop_action": desktop_action,
        "backup_dir": backup_dir.as_ref().map(|p| p.to_string_lossy().to_string()),
        "desktop_file": desktop.to_string_lossy(),
    }))
}

fn run_as_user(user: &DesktopUser, program: &str, args: &[&str]) -> Result<std::process::Output, String> {
    let runtime = user
        .runtime_dir
        .clone()
        .unwrap_or_else(|| PathBuf::from(format!("/run/user/{}", user.uid)));
    let bus = format!("unix:path={}/bus", runtime.display());
    let mut cmd = Command::new(program);
    cmd.args(args)
        .env_clear()
        .env("PATH", "/usr/bin:/bin")
        .env("XDG_RUNTIME_DIR", &runtime)
        .env("DBUS_SESSION_BUS_ADDRESS", &bus)
        .env("HOME", &user.home)
        .env("USER", &user.name)
        .env("LANG", "C.UTF-8");
    let _ = cmd.uid(user.uid);
    let _ = cmd.gid(user.gid);
    cmd.output()
        .map_err(|e| format!("falha ao executar {program}: {e}"))
}

fn gdbus_call(user: &DesktopUser, method: &str, args: &[String]) -> Result<String, String> {
    let mut full: Vec<String> = vec![
        "call".into(),
        "--session".into(),
        "--dest".into(),
        "org.kde.kglobalaccel".into(),
        "--object-path".into(),
        "/kglobalaccel".into(),
        "--method".into(),
        format!("org.kde.KGlobalAccel.{method}"),
    ];
    full.extend(args.iter().cloned());
    let refs: Vec<&str> = full.iter().map(|s| s.as_str()).collect();
    let out = run_as_user(user, "gdbus", &refs)?;
    if !out.status.success() {
        return Err(format!(
            "gdbus {method} rc={}: {}",
            out.status.code().unwrap_or(-1),
            String::from_utf8_lossy(&out.stderr).trim()
        ));
    }
    Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
}

fn refresh_sycoca(user: &DesktopUser) -> Value {
    let out = run_as_user(user, "timeout", &["5", "kbuildsycoca6", "--noincremental"]);
    match out {
        Ok(o) => json!({
            "ok": o.status.success(),
            "rc": o.status.code().unwrap_or(-1),
            "stderr": String::from_utf8_lossy(&o.stderr).trim(),
        }),
        Err(e) => json!({"ok": false, "error": e}),
    }
}

fn rog_action_id() -> String {
    "['org.opengamingcollective.rog-control-center','toggle_rog','ROG Control Center','Open/Close ROG Control Center']"
        .to_string()
}

fn tuf_action_id() -> String {
    "['asustuf-control.desktop','_launch','TUF Control','Abrir TUF Control']".to_string()
}

fn rog_live_key_codes(restored_rog_line: &str) -> Result<Vec<i32>, String> {
    let value = restored_rog_line
        .trim()
        .strip_prefix("toggle_rog=")
        .unwrap_or(restored_rog_line.trim());
    let first = value.split(',').next().unwrap_or("").trim();
    if first.is_empty() || first.eq_ignore_ascii_case("none") {
        return Ok(Vec::new());
    }
    if let Some(rest) = first.strip_prefix("Launch (").and_then(|s| s.strip_suffix(')')) {
        if let Ok(n) = rest.trim().parse::<i32>() {
            if (0..=9).contains(&n) {
                // Qt::Key_Launch0 = 0x010000a2; Launch (3) = 0x010000a5.
                return Ok(vec![0x010000a2 + n]);
            }
        }
    }
    let _ = LAUNCH3_KEY_CODE;
    Err(format!("tecla ROG não suportada no reload ao vivo: {first}"))
}

fn key_codes_gvariant(codes: &[i32]) -> String {
    if codes.is_empty() {
        "@ai []".to_string()
    } else {
        let vals: Vec<String> = codes.iter().map(|c| c.to_string()).collect();
        format!("@ai [{}]", vals.join(", "))
    }
}

/// Registra/ativa o atalho no kglobalaccel em execução via D-Bus (Plasma 6.8+,
/// onde `org.kde.kglobalaccel` é hospedado pelo KWin e não há
/// `plasma-kglobalaccel.service`). O componente de serviço chama-se
/// `asustuf-control.desktop` e aparece em `/component/asustuf_control_desktop`.
pub fn reload_live_enable(user: &DesktopUser) -> Value {
    let sycoca = refresh_sycoca(user);
    let tuf = tuf_action_id();
    let mut last_err = String::new();
    let mut registered = false;
    for attempt in 0..2 {
        match gdbus_call(user, "doRegister", &[tuf.clone()]) {
            Ok(_) => {
                registered = true;
                break;
            }
            Err(e) => {
                last_err = e;
                if attempt == 0 {
                    let _ = refresh_sycoca(user);
                    thread::sleep(Duration::from_millis(250));
                }
            }
        }
    }
    if !registered {
        return json!({
            "ok": false,
            "method": "dbus",
            "error": last_err,
            "sycoca": sycoca,
        });
    }
    // O componente de serviço é registrado com doRegister e ativado com
    // setShortcut usando SetPresent(2) | NoAutoloading(4). setForeignShortcut
    // não envia SetPresent: o atalho aparecia em shortcutKeys e o
    // invokeShortcut funcionava, mas processKey() o ignorava na tecla física
    // porque o GlobalShortcut continuava com isPresent/isActive falsos.
    let keys = key_codes_gvariant(&[LAUNCH3_KEY_CODE]);
    let set_out = match gdbus_call(
        user,
        "setShortcut",
        &[tuf.clone(), keys.clone(), "6".to_string()],
    ) {
        Ok(out) => out,
        Err(e) => {
            return json!({
                "ok": false,
                "method": "dbus",
                "error": e,
                "sycoca": sycoca,
            });
        }
    };
    if !set_out.contains(&LAUNCH3_KEY_CODE.to_string()) {
        return json!({
            "ok": false,
            "method": "dbus",
            "error": format!("setShortcut não confirmou a tecla: {set_out}"),
            "sycoca": sycoca,
        });
    }

    // Só libera o ROG depois que o TUF já está ativo; assim uma falha no
    // registro do TUF não deixa a tecla sem dono.
    let st = shortcut_state_at(&user.home);
    let mut rog_cleared = false;
    if st["rog_section_present"] == true {
        if gdbus_call(
            user,
            "setForeignShortcut",
            &[rog_action_id(), "@ai []".to_string()],
        )
        .is_ok()
        {
            rog_cleared = true;
        }
    }
    thread::sleep(Duration::from_millis(750));
    let verify = gdbus_call(user, "shortcutKeys", &[tuf]).ok();
    let active = verify
        .as_deref()
        .map(|s| s.contains(&LAUNCH3_KEY_CODE.to_string()))
        .unwrap_or(false);
    json!({
        "ok": true,
        "method": "dbus",
        "setter": "setShortcut",
        "flags": 6,
        "component": "asustuf-control.desktop",
        "component_path": "/component/asustuf_control_desktop",
        "registered": true,
        "rog_cleared_live": rog_cleared,
        "active": active,
        "sycoca": sycoca,
    })
}

/// Atualiza o kglobalaccel em execução após o disable: limpa `_launch` do TUF
/// e restaura o atalho ROG no registro vivo (se ele existia originalmente).
pub fn reload_live_disable(user: &DesktopUser, restored_rog_line: &str) -> Value {
    let tuf = tuf_action_id();
    let rog = rog_action_id();
    let mut warnings: Vec<String> = Vec::new();
    if let Err(e) = gdbus_call(
        user,
        "setForeignShortcut",
        &[tuf.clone(), "@ai []".to_string()],
    ) {
        return json!({
            "ok": false,
            "method": "dbus",
            "error": e,
        });
    }
    let mut rog_restored_live = false;
    if !restored_rog_line.trim().is_empty() {
        match rog_live_key_codes(restored_rog_line) {
            Ok(codes) => {
                let keys = key_codes_gvariant(&codes);
                match gdbus_call(user, "setForeignShortcut", &[rog.clone(), keys]) {
                    Ok(_) => rog_restored_live = true,
                    Err(e) => warnings.push(e),
                }
            }
            Err(e) => warnings.push(e),
        }
    }
    thread::sleep(Duration::from_millis(750));
    json!({
        "ok": true,
        "method": "dbus",
        "rog_restored_live": rog_restored_live,
        "warnings": warnings,
    })
}

/// Reinicia apenas o serviço globalaccel do usuário gráfico real, no barramento
/// da sessão dele. Em Plasma 6.8+ o serviço pode não existir (o kglobalaccel é
/// hospedado pelo KWin); nesse caso retorna skipped em vez de erro fatal.
pub fn restart_kglobalaccel(user: &DesktopUser) -> Value {
    let runtime = user
        .runtime_dir
        .clone()
        .unwrap_or_else(|| PathBuf::from(format!("/run/user/{}", user.uid)));
    if !runtime.is_dir() {
        return json!({
            "ok": false,
            "error": format!("XDG_RUNTIME_DIR do usuário ausente: {}", runtime.display()),
        });
    }
    let bus = format!("unix:path={}/bus", runtime.display());
    let mut check = Command::new("systemctl");
    check.args(["--user", "--no-legend", "list-unit-files", "plasma-kglobalaccel.service"])
        .env_clear()
        .env("PATH", "/usr/bin:/bin")
        .env("XDG_RUNTIME_DIR", &runtime)
        .env("DBUS_SESSION_BUS_ADDRESS", &bus)
        .env("HOME", &user.home)
        .env("USER", &user.name);
    let _ = check.uid(user.uid);
    let _ = check.gid(user.gid);
    let unit_exists = check
        .output()
        .map(|o| {
            o.status.success()
                && String::from_utf8_lossy(&o.stdout).contains("plasma-kglobalaccel.service")
        })
        .unwrap_or(false);
    if !unit_exists {
        return json!({
            "ok": false,
            "skipped": true,
            "service": "plasma-kglobalaccel.service",
            "error": "serviço plasma-kglobalaccel.service inexistente nesta versão; org.kde.kglobalaccel é hospedado pelo KWin",
        });
    }
    let mut cmd = Command::new("systemctl");
    cmd.args(["--user", "restart", "plasma-kglobalaccel.service"])
        .env_clear()
        .env("PATH", "/usr/bin:/bin")
        .env("XDG_RUNTIME_DIR", &runtime)
        .env("DBUS_SESSION_BUS_ADDRESS", &bus)
        .env("HOME", &user.home)
        .env("USER", &user.name);
    let _ = cmd.uid(user.uid);
    let _ = cmd.gid(user.gid);
    match cmd.output() {
        Ok(out) => json!({
            "ok": out.status.success(),
            "rc": out.status.code().unwrap_or(-1),
            "stdout": String::from_utf8_lossy(&out.stdout).trim(),
            "stderr": String::from_utf8_lossy(&out.stderr).trim(),
            "service": "plasma-kglobalaccel.service",
        }),
        Err(e) => json!({
            "ok": false,
            "error": format!("falha ao executar systemctl --user: {e}"),
            "service": "plasma-kglobalaccel.service",
        }),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_root(tag: &str) -> PathBuf {
        let base = env::temp_dir().join(format!(
            "asustuf-shortcut-{tag}-{}-{}",
            std::process::id(),
            now_nanos()
        ));
        fs::create_dir_all(&base).unwrap();
        base
    }

    fn fake_home(tag: &str) -> PathBuf {
        let root = temp_root(tag);
        let home = root.join("home");
        fs::create_dir_all(home.join(".config")).unwrap();
        fs::write(
            home.join(".config/kglobalshortcutsrc"),
            "[org.opengamingcollective.rog-control-center]\n_k_friendly_name=ROG Control Center\ntoggle_rog=Launch (3),Launch (3),Open/Close ROG Control Center\n\n[Outro]\nfoo=bar\n",
        )
        .unwrap();
        home
    }

    fn ids_for(home: &Path) -> (u32, u32) {
        let md = fs::metadata(home).unwrap();
        (md.uid(), md.gid())
    }

    #[test]
    fn state_detecta_rog_tuf_e_conflito() {
        let home = fake_home("state");
        let (uid, gid) = ids_for(&home);
        let backup = home.parent().unwrap().join("backups");
        let st = shortcut_state_at(&home);
        assert_eq!(st["owner"], "rog-control-center");
        assert_eq!(st["enabled"], false);
        assert!(st["warning"].is_null());

        let out = enable_at(&home, uid, gid, "teste", &backup).unwrap();
        assert_eq!(out["ok"], true);
        assert_eq!(out["changed"], true);
        let st = shortcut_state_at(&home);
        assert_eq!(st["owner"], "tuf-control");
        assert_eq!(st["enabled"], true);
        assert_eq!(st["rog_shortcut"], "none");

        // Simula ambos ativos: warning presente e owner tuf-control.
        let cfg = home.join(".config/kglobalshortcutsrc");
        let text = fs::read_to_string(&cfg).unwrap().replace(
            "toggle_rog=none",
            "toggle_rog=Launch (3),Launch (3),Open/Close ROG Control Center",
        );
        fs::write(&cfg, text).unwrap();
        let st = shortcut_state_at(&home);
        assert_eq!(st["owner"], "tuf-control");
        assert_eq!(st["both_active"], true);
        assert!(st["warning"].as_str().unwrap().contains("Ambos"));
        let _ = fs::remove_dir_all(home.parent().unwrap());
    }

    #[test]
    fn enable_state_disable_restaura_e_preserva_outros() {
        let home = fake_home("cycle");
        let (uid, gid) = ids_for(&home);
        let backup = home.parent().unwrap().join("backups");
        let cfg = home.join(".config/kglobalshortcutsrc");
        let original = fs::read_to_string(&cfg).unwrap();
        fs::set_permissions(&cfg, fs::Permissions::from_mode(0o640)).unwrap();

        let out = enable_at(&home, uid, gid, "teste", &backup).unwrap();
        let bdir = PathBuf::from(out["backup_dir"].as_str().unwrap());
        assert!(bdir.is_dir());
        assert!(bdir.join("manifest.json").is_file());
        assert!(bdir.join("kglobalshortcutsrc").is_file());
        let manifest: Value =
            serde_json::from_str(&fs::read_to_string(bdir.join("manifest.json")).unwrap()).unwrap();
        assert_eq!(manifest["uid"], uid);
        assert!(manifest["previous_rog_line"]
            .as_str()
            .unwrap()
            .contains("Open/Close ROG Control Center"));

        let desktop = home.join(".local/share/applications/asustuf-control.desktop");
        let dtext = fs::read_to_string(&desktop).unwrap();
        assert!(dtext.contains("Type=Application"));
        assert!(dtext.contains("Exec=/usr/local/bin/asustuf-control"));
        assert!(dtext.contains("Name=TUF Control"));
        assert!(dtext.contains("NoDisplay=true"));
        assert!(dtext.contains("StartupNotify=false"));
        assert!(dtext.contains("X-KDE-GlobalAccel-CommandShortcut=true"));
        assert_eq!(fs::metadata(&desktop).unwrap().uid(), uid);
        assert_eq!(fs::metadata(&desktop).unwrap().gid(), gid);
        assert_eq!(fs::metadata(&cfg).unwrap().uid(), uid);
        assert_eq!(fs::metadata(&cfg).unwrap().permissions().mode() & 0o777, 0o640);

        let text = fs::read_to_string(&cfg).unwrap();
        assert!(text.contains("[org.opengamingcollective.rog-control-center]"));
        assert!(text.contains("toggle_rog=none"));
        assert!(text.contains("[services][asustuf-control.desktop]"));
        assert!(text.contains("_launch=Launch (3)"));
        assert!(text.contains("[Outro]\nfoo=bar"));

        // enable idempotente não cria novo backup.
        let count_before = fs::read_dir(&backup).unwrap().count();
        let out2 = enable_at(&home, uid, gid, "teste", &backup).unwrap();
        assert_eq!(out2["changed"], false);
        assert_eq!(out2["idempotent"], true);
        assert_eq!(fs::read_dir(&backup).unwrap().count(), count_before);

        let dis = disable_at(&home, uid, gid, &backup).unwrap();
        assert_eq!(dis["ok"], true);
        assert_eq!(dis["enabled"], false);
        let restored = fs::read_to_string(&cfg).unwrap();
        assert!(restored.contains("toggle_rog=Launch (3),Launch (3),Open/Close ROG Control Center"));
        assert!(restored.contains("_launch=none"));
        assert!(restored.contains("[Outro]\nfoo=bar"));
        assert!(!desktop.exists());
        assert!(backup.is_dir());

        // disable idempotente não altera mais nada.
        let dis2 = disable_at(&home, uid, gid, &backup).unwrap();
        assert_eq!(dis2["ok"], true);
        assert_eq!(dis2["idempotent"], true);
        assert_eq!(fs::read_to_string(&cfg).unwrap(), restored);
        let _ = fs::remove_dir_all(home.parent().unwrap());
        let _ = original;
    }

    #[test]
    fn disable_sem_backup_restaura_padrao_e_remove_so_comando_do_helper() {
        let home = fake_home("nobackup");
        let (uid, gid) = ids_for(&home);
        let backup = home.parent().unwrap().join("backups");
        let cfg = home.join(".config/kglobalshortcutsrc");
        let text = fs::read_to_string(&cfg).unwrap().replace(
            "Launch (3),Launch (3),Open/Close ROG Control Center",
            "none,none,Open/Close ROG Control Center",
        );
        fs::write(&cfg, text).unwrap();
        let desktop = home.join(".local/share/applications/asustuf-control.desktop");
        fs::create_dir_all(desktop.parent().unwrap()).unwrap();
        fs::write(&desktop, desktop_entry_text()).unwrap();

        let out = disable_at(&home, uid, gid, &backup).unwrap();
        assert_eq!(out["ok"], true);
        assert_eq!(out["desktop_action"], "removed");
        let restored = fs::read_to_string(&cfg).unwrap();
        // Sem backup, a seção ROG preexistente com toggle_rog=none não deve
        // ser reativada silenciosamente.
        assert!(restored.contains("toggle_rog=none"));
        assert!(!restored.contains("toggle_rog=Launch (3)"));
        assert!(restored.contains("_launch=none"));
        assert!(!desktop.exists());
        let _ = fs::remove_dir_all(home.parent().unwrap());
    }

    #[test]
    fn sem_rog_original_enable_disable_nao_cria_nem_ativa_rog() {
        let root = temp_root("no-rog");
        let home = root.join("home");
        fs::create_dir_all(home.join(".config")).unwrap();
        let cfg = home.join(".config/kglobalshortcutsrc");
        fs::write(&cfg, "[Outro]\nfoo=bar\n").unwrap();
        let (uid, gid) = ids_for(&home);
        let backup = root.join("backups");

        enable_at(&home, uid, gid, "teste", &backup).unwrap();
        let enabled = fs::read_to_string(&cfg).unwrap();
        assert!(enabled.contains("[services][asustuf-control.desktop]"));
        assert!(enabled.contains("_launch=Launch (3)"));
        assert!(!enabled.contains("toggle_rog="));
        let desktop = home.join(".local/share/applications/asustuf-control.desktop");
        assert!(desktop.is_file());

        disable_at(&home, uid, gid, &backup).unwrap();
        let disabled = fs::read_to_string(&cfg).unwrap();
        assert!(disabled.contains("[Outro]\nfoo=bar"));
        assert!(!disabled.contains("rog-control-center"));
        assert!(!disabled.contains("toggle_rog="));
        assert!(!disabled.contains("toggle_rog=Launch (3)"));
        assert!(disabled.contains("_launch=none"));
        assert!(!desktop.exists());
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn rog_existente_sem_toggle_restaura_padrao() {
        let root = temp_root("rog-no-key");
        let home = root.join("home");
        fs::create_dir_all(home.join(".config")).unwrap();
        let cfg = home.join(".config/kglobalshortcutsrc");
        fs::write(
            &cfg,
            "[org.opengamingcollective.rog-control-center]\n_k_friendly_name=ROG Control Center\n\n[Outro]\nfoo=bar\n",
        )
        .unwrap();
        let (uid, gid) = ids_for(&home);
        let backup = root.join("backups");

        enable_at(&home, uid, gid, "teste", &backup).unwrap();
        let enabled = fs::read_to_string(&cfg).unwrap();
        assert!(enabled.contains("toggle_rog=none"));
        disable_at(&home, uid, gid, &backup).unwrap();
        let disabled = fs::read_to_string(&cfg).unwrap();
        assert!(disabled.contains("toggle_rog=Launch (3),Launch (3),Open/Close ROG Control Center"));
        assert!(disabled.contains("_k_friendly_name=ROG Control Center"));
        assert!(disabled.contains("[Outro]\nfoo=bar"));
        assert!(disabled.contains("_launch=none"));
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn rog_preexistente_inativo_permanece_none_no_disable() {
        let home = fake_home("rog-none");
        let (uid, gid) = ids_for(&home);
        let backup = home.parent().unwrap().join("backups");
        let cfg = home.join(".config/kglobalshortcutsrc");
        let text = fs::read_to_string(&cfg).unwrap().replace(
            "toggle_rog=Launch (3),Launch (3),Open/Close ROG Control Center",
            "toggle_rog=none",
        );
        fs::write(&cfg, text).unwrap();
        enable_at(&home, uid, gid, "teste", &backup).unwrap();
        disable_at(&home, uid, gid, &backup).unwrap();
        let restored = fs::read_to_string(&cfg).unwrap();
        assert!(restored.contains("toggle_rog=none"));
        assert!(!restored.contains("toggle_rog=Launch (3)"));
        let _ = fs::remove_dir_all(home.parent().unwrap());
    }

    #[test]
    fn desktop_preexistente_e_restaurado_no_disable() {
        let home = fake_home("preexist");
        let (uid, gid) = ids_for(&home);
        let backup = home.parent().unwrap().join("backups");
        let desktop = home.join(".local/share/applications/asustuf-control.desktop");
        fs::create_dir_all(desktop.parent().unwrap()).unwrap();
        fs::write(&desktop, "[Desktop Entry]\nName=Meu TUF custom\n").unwrap();
        fs::set_permissions(&desktop, fs::Permissions::from_mode(0o600)).unwrap();
        enable_at(&home, uid, gid, "teste", &backup).unwrap();
        assert!(fs::read_to_string(&desktop).unwrap().contains("Exec=/usr/local/bin/asustuf-control"));
        disable_at(&home, uid, gid, &backup).unwrap();
        assert_eq!(
            fs::read_to_string(&desktop).unwrap(),
            "[Desktop Entry]\nName=Meu TUF custom\n"
        );
        assert_eq!(fs::metadata(&desktop).unwrap().permissions().mode() & 0o777, 0o600);
        let _ = fs::remove_dir_all(home.parent().unwrap());
    }

    #[test]
    fn disable_restaura_valor_anterior_do_rog_salvo_no_backup() {
        let home = fake_home("customrog");
        let (uid, gid) = ids_for(&home);
        let backup = home.parent().unwrap().join("backups");
        let cfg = home.join(".config/kglobalshortcutsrc");
        let text = fs::read_to_string(&cfg).unwrap().replace(
            "Launch (3),Launch (3),Open/Close ROG Control Center",
            "Launch (5),Launch (5),Abrir ROG custom",
        );
        fs::write(&cfg, text).unwrap();
        enable_at(&home, uid, gid, "teste", &backup).unwrap();
        let after_enable = fs::read_to_string(&cfg).unwrap();
        assert!(after_enable.contains("toggle_rog=none"));
        disable_at(&home, uid, gid, &backup).unwrap();
        let restored = fs::read_to_string(&cfg).unwrap();
        assert!(restored.contains("toggle_rog=Launch (5),Launch (5),Abrir ROG custom"));
        assert!(restored.contains("_launch=none"));
        let _ = fs::remove_dir_all(home.parent().unwrap());
    }

    #[test]
    fn backup_falho_aborta_antes_de_escrever() {
        let home = fake_home("backupfail");
        let (uid, gid) = ids_for(&home);
        // backup_root é um arquivo: create_dir_all falha antes de qualquer escrita.
        let bad_root = home.parent().unwrap().join("backup-root-file");
        fs::write(&bad_root, "nao e diretorio").unwrap();
        let cfg = home.join(".config/kglobalshortcutsrc");
        let before = fs::read_to_string(&cfg).unwrap();
        let err = enable_at(&home, uid, gid, "teste", &bad_root).unwrap_err();
        assert!(err.contains("backup"), "{err}");
        assert_eq!(fs::read_to_string(&cfg).unwrap(), before);
        assert!(!home.join(".local/share/applications/asustuf-control.desktop").exists());
        let _ = fs::remove_dir_all(home.parent().unwrap());
    }

    #[test]
    fn resolve_desktop_user_rejeita_root_em_fixture() {
        // Não altera env global em paralelo: apenas confirma a regra pura.
        assert!(is_root_home(Path::new("/root")));
    }
}
