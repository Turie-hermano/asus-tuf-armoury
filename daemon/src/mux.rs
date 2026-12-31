//! MUX experimental: consentimento root-owned, gate de compatibilidade e
//! execução da troca ao vivo.
//!
//! Este módulo é compartilhado pelo helper geral (admin) e pela entrada
//! estreita `asustuf-mux-agent`. Nenhum caminho aqui troca o MUX pelo firmware
//! ou carrega módulos por conta própria: a única execução possível é o script
//! validado `driver/bin/asustuf-mux-switch`, depois de consentimento e gate.

use crate::{
    cmd_output, cmd_output_env, cmd_output_sanitized, driver_root, module_abi,
    nvidia_driver_version, now_epoch, panel_mux_state, read_trim, sha256_file,
};
use serde_json::{json, Value};
use std::fs;
use std::fs::OpenOptions;
use std::io::Write;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::os::unix::io::AsRawFd;
use std::path::{Path, PathBuf};
use std::thread;
use std::time::{Duration, Instant};

pub const MUX_CONSENT_PATH: &str = "/var/lib/asustuf/mux-consent.json";
pub const SUPPORTED_MUX_MODEL: &str = "FX507VV";
pub const MUX_SWITCH_LOCK_PATH: &str = "/run/asustuf-mux/switch.lock";
const MUX_SWITCH_LOCK_TIMEOUT: Duration = Duration::from_secs(90);

// flock(2) sem crate extra: o lock é mantido pelo fd aberto enquanto a troca
// (preflight + script + reaplicação de brilho) estiver em andamento e liberado
// automaticamente pelo kernel se o processo morrer.
extern "C" {
    fn flock(fd: i32, operation: i32) -> i32;
}
const LOCK_EX: i32 = 2;
const LOCK_NB: i32 = 4;

/// Serializa trocas de MUX entre auto-mux, helper admin e agente estreito.
/// Duas chamadas concorrentes para o mesmo alvo são aceitas em fila; a
/// segunda executa depois e o próprio script detecta que o painel já está no
/// destino (no-op). Alvos diferentes também são serializados, sem preflights
/// concorrentes nem carregamento duplo do módulo.
fn acquire_mux_switch_lock_at(path: &Path, timeout: Duration) -> Result<fs::File, String> {
    if let Some(parent) = path.parent() {
        if !parent.as_os_str().is_empty() {
            fs::create_dir_all(parent)
                .map_err(|e| format!("criar diretório do lock {}: {e}", parent.display()))?;
        }
    }
    let file = OpenOptions::new()
        .create(true)
        .read(true)
        .write(true)
        .open(path)
        .map_err(|e| format!("abrir lock {}: {e}", path.display()))?;
    let started = Instant::now();
    loop {
        let rc = unsafe { flock(file.as_raw_fd(), LOCK_EX | LOCK_NB) };
        if rc == 0 {
            let _ = file.set_len(0);
            let mut f = &file;
            let _ = writeln!(
                f,
                "pid={} started={}",
                std::process::id(),
                now_epoch()
            );
            let _ = f.sync_all();
            return Ok(file);
        }
        let err = std::io::Error::last_os_error();
        let would_block = err.kind() == std::io::ErrorKind::WouldBlock
            || err.raw_os_error() == Some(11);
        if !would_block {
            return Err(format!("flock {}: {err}", path.display()));
        }
        if started.elapsed() >= timeout {
            return Err(format!(
                "outra troca de MUX já está em andamento (lock {} ocupado há {}s)",
                path.display(),
                timeout.as_secs()
            ));
        }
        thread::sleep(Duration::from_millis(100));
    }
}

/// Raiz do driver usada por caminhos privilegiados: não honra variáveis de
/// ambiente que poderiam apontar para scripts controlados pelo usuário.
pub fn driver_root_trusted(root: &Path) -> PathBuf {
    let looks_like_driver = |p: &Path| {
        p.join("kernel/asustufmux.c").is_file() || p.join("bin/asustuf-mux-switch").is_file()
    };
    for c in [
        root.join("driver"),
        root.to_path_buf(),
        PathBuf::from("/usr/local/lib/asustuf-control"),
        PathBuf::from("/usr/local/lib/asustuf"),
    ] {
        if looks_like_driver(&c) {
            return c;
        }
    }
    root.join("driver")
}

/// Gate exato de modelo: o último token do DMI product_name deve ser apenas
/// `FX507VV` (aceita repetição separada por `_`, como
/// `ASUS TUF Gaming F15 FX507VV_FX507VV`, mas recusa FX507VU/FX507VV2 etc.).
pub fn model_is_fx507vv(model: &str) -> bool {
    let last = model.trim().split_whitespace().last().unwrap_or("");
    if last.is_empty() {
        return false;
    }
    last.split('_').all(|p| p == SUPPORTED_MUX_MODEL)
}

pub fn live_model() -> String {
    read_trim("/sys/class/dmi/id/product_name").unwrap_or_default()
}

/// Executa somente `asustuf-mux-compat assert` (quando presente) e devolve o
/// resultado estruturado. É chamado a cada troca para pegar mudança de kernel
/// ou ABI do driver NVIDIA.
pub fn compat_assert(driver_root: &Path) -> Value {
    let script = driver_root.join("bin/asustuf-mux-compat");
    if !script.is_file() {
        // Fail-closed: sem o script oficial de compatibilidade não há como
        // verificar kernel/vermagic/ABI; nunca autoriza MUX ao vivo.
        return json!({
            "available": false,
            "ok": false,
            "rc": 127,
            "error": "driver/bin/asustuf-mux-compat ausente",
            "skipped": "driver/bin/asustuf-mux-compat ausente",
        });
    }
    // Nunca deixa fixtures de teste (`ASUSTUF_MUX_TEST_*`) influenciarem um
    // gate privilegiado: o compat lê essas variáveis apenas em testes.
    let (rc, out, err) = cmd_output_sanitized(
        script.to_string_lossy().as_ref(),
        &["assert"],
        &[],
        &["ASUSTUF_MUX_TEST_"],
    );
    json!({
        "available": true,
        "ok": rc == 0,
        "rc": rc,
        "stdout": out.trim(),
        "stderr": err.trim(),
    })
}

/// Consulta `asustuf-mux-compat status --json` (sem variáveis de fixture).
pub fn compat_status(driver_root: &Path) -> Value {
    let script = driver_root.join("bin/asustuf-mux-compat");
    if !script.is_file() {
        return json!({
            "available": false,
            "state": "compat_missing",
            "reasons": ["driver/bin/asustuf-mux-compat ausente"],
            "model_supported": false,
            "display_mux_detected": false,
        });
    }
    let (rc, out, err) = cmd_output_sanitized(
        script.to_string_lossy().as_ref(),
        &["status", "--json"],
        &[],
        &["ASUSTUF_MUX_TEST_"],
    );
    match serde_json::from_str::<Value>(out.trim()) {
        Ok(mut v) => {
            if let Some(obj) = v.as_object_mut() {
                obj.entry("available").or_insert_with(|| json!(rc == 0));
                obj.entry("rc").or_insert_with(|| json!(rc));
            }
            v
        }
        Err(e) => json!({
            "available": false,
            "state": "compat_parse_error",
            "rc": rc,
            "reasons": [format!("saída JSON inválida do compat: {e}"), err.trim().to_string()],
            "model_supported": false,
            "display_mux_detected": false,
        }),
    }
}

/// Compatibilidade de assinatura histórica: hoje consulta o compat fresco a
/// cada chamada (sem cache), pois instalar/remover/recompilar o módulo no mesmo
/// kernel ou atualizar o driver pode mudar `missing_module`/`ready` sem mudar
/// raiz+kernel+versão NVIDIA. Chamadas ao compat são leves (modinfo/sysfs).
pub fn compat_status_cached(root: &Path) -> Value {
    compat_status(&driver_root_trusted(root))
}

pub fn gate_evaluate(model: &str, compat: &Value) -> Value {
    let model_ok = model_is_fx507vv(model);
    let compat_available = compat.get("available").and_then(|v| v.as_bool()).unwrap_or(false);
    // Fail-closed: exige compat presente, ok=true E rc=0. Um compat ausente,
    // com erro ou com formato inesperado NUNCA libera o MUX, mesmo que a ABI
    // NVIDIA coincida ou que exista algum campo ok=true sem rc.
    let compat_rc_ok = compat.get("rc").and_then(|v| v.as_i64()) == Some(0);
    let compat_ok = compat_available
        && compat.get("ok").and_then(|v| v.as_bool()).unwrap_or(false)
        && compat_rc_ok;
    let ok = model_ok && compat_ok;
    json!({
        "ok": ok,
        "model": model,
        "model_supported": SUPPORTED_MUX_MODEL,
        "model_ok": model_ok,
        "compat_ok": compat_ok,
        "compat": compat,
    })
}

/// Gate ao vivo. Sem `asustuf-mux-compat assert` rc=0 o resultado é sempre
/// recusado. O fallback ABI (módulo x NVIDIA) é apenas diagnóstico: quando a
/// ABI coincide ele não libera nada; quando diverge, apenas registra o motivo.
pub fn gate_check_live(root: &Path, driver_root: &Path, model: &str) -> Value {
    let mut compat = compat_assert(driver_root);
    if compat.get("available").and_then(|v| v.as_bool()) != Some(true)
        || compat.get("ok").and_then(|v| v.as_bool()) != Some(true)
    {
        if let (Some(abi), Some(drv)) = (module_abi(root), nvidia_driver_version()) {
            let matches = abi == drv;
            if let Some(obj) = compat.as_object_mut() {
                obj.insert("fallback_abi_check".into(), json!(true));
                obj.insert("module_abi".into(), json!(abi));
                obj.insert("nvidia_driver".into(), json!(drv));
                obj.insert("abi_match".into(), json!(matches));
                if !matches {
                    obj.insert("error".into(), json!("ABI do módulo diverge do driver NVIDIA"));
                }
            }
            // Mesmo com ABI coincidente, compat ausente/inválido continua
            // bloqueando: só o compat assert rc=0 pode autorizar.
            if let Some(obj) = compat.as_object_mut() {
                obj.insert("ok".into(), json!(false));
                obj.remove("rc");
            }
        }
    }
    gate_evaluate(model, &compat)
}

fn consent_owner_ok(path: &Path) -> bool {
    let Ok(meta) = fs::metadata(path) else {
        return false;
    };
    if meta.uid() != 0 {
        return false;
    }
    // Root-owned e sem escrita para grupo/outros.
    meta.permissions().mode() & 0o022 == 0
}

pub fn consent_document_valid(doc: &Value, current_model: &str) -> bool {
    if doc.get("enabled").and_then(|v| v.as_bool()) != Some(true) {
        return false;
    }
    if doc.get("model").and_then(|v| v.as_str()) != Some(current_model) {
        return false;
    }
    if doc.get("timestamp").and_then(|v| v.as_u64()).unwrap_or(0) == 0 {
        return false;
    }
    true
}

pub fn consent_status_at(path: &Path, current_model: &str, require_root_owner: bool) -> Value {
    let doc = fs::read_to_string(path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok());
    let owner_ok = if require_root_owner {
        consent_owner_ok(path)
    } else {
        path.is_file()
    };
    let valid = owner_ok
        && doc
            .as_ref()
            .map(|d| consent_document_valid(d, current_model))
            .unwrap_or(false);
    let reason = if valid {
        Value::Null
    } else if !path.is_file() {
        Value::String("consentimento ausente".into())
    } else if !owner_ok {
        Value::String("arquivo de consentimento não é root-owned/seguro".into())
    } else if doc.is_none() {
        Value::String("JSON de consentimento inválido".into())
    } else if doc
        .as_ref()
        .and_then(|d| d.get("model"))
        .and_then(|v| v.as_str())
        != Some(current_model)
    {
        Value::String("consentimento foi dado para outro modelo".into())
    } else {
        Value::String("consentimento desativado".into())
    };
    json!({
        "ok": true,
        "enabled": valid,
        "valid": valid,
        "path": path.to_string_lossy(),
        "reason": reason,
        "consent": doc.unwrap_or(Value::Null),
    })
}

pub fn consent_enable_at(path: &Path, current_model: &str) -> Result<Value, String> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| format!("criar {}: {e}", parent.display()))?;
    }
    let doc = json!({
        "schema": 1,
        "enabled": true,
        "model": current_model,
        "timestamp": now_epoch(),
        "warning": "troca experimental de MUX com a sessão viva; pode apagar a tela",
    });
    let text = serde_json::to_string_pretty(&doc).map_err(|e| e.to_string())? + "\n";
    let tmp = path.with_file_name(format!(
        ".{}.tmp-{}",
        path.file_name().and_then(|s| s.to_str()).unwrap_or("mux-consent.json"),
        std::process::id()
    ));
    let mut f = OpenOptions::new()
        .create(true)
        .truncate(true)
        .write(true)
        .open(&tmp)
        .map_err(|e| format!("gravar {}: {e}", tmp.display()))?;
    f.write_all(text.as_bytes())
        .map_err(|e| format!("gravar {}: {e}", tmp.display()))?;
    let _ = f.sync_all();
    let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(0o644));
    fs::rename(&tmp, path).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("renomear {} -> {}: {e}", tmp.display(), path.display())
    })?;
    Ok(consent_status_at(path, current_model, false))
}

pub fn consent_disable_at(path: &Path) -> Result<Value, String> {
    match fs::remove_file(path) {
        Ok(()) => {}
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
        Err(e) => return Err(format!("remover {}: {e}", path.display())),
    }
    Ok(json!({
        "ok": true,
        "enabled": false,
        "valid": false,
        "removed": true,
        "path": path.to_string_lossy(),
    }))
}

/// Decisão pura de autorização, usada nos testes e no fluxo real.
pub fn mux_authorization_verdict(
    consent_valid: bool,
    explicit_confirm: bool,
    allow_explicit: bool,
    gate: &Value,
) -> Value {
    let gate_ok = gate.get("ok").and_then(|v| v.as_bool()).unwrap_or(false);
    if !gate_ok {
        return json!({
            "ok": false,
            "code": "MUX_GATE_FAILED",
            "error": "troca de MUX recusada pelo gate de compatibilidade (modelo FX507VV exato e driver/kernel compatíveis)",
            "gate": gate,
        });
    }
    let explicit_ok = allow_explicit && explicit_confirm;
    if !consent_valid && !explicit_ok {
        return json!({
            "ok": false,
            "code": "MUX_CONSENT_REQUIRED",
            "error": "consentimento para MUX experimental ausente. Ative uma vez com 'asustuf-helper mux consent enable' (pede admin) e use o mux-agent; ou, no helper geral com admin, use 'mux switch <alvo> --confirm-live-mux'.",
            "hint": "asustuf-helper mux consent enable",
            "gate": gate,
        });
    }
    json!({"ok": true, "gate": gate, "consent_valid": consent_valid, "explicit_confirm": explicit_ok})
}

pub fn check_authorization(
    root: &Path,
    driver_root_path: &Path,
    consent_path: &Path,
    current_model: &str,
    allow_explicit: bool,
    explicit_confirm: bool,
    require_root_owner: bool,
) -> Value {
    let gate = gate_check_live(root, driver_root_path, current_model);
    let consent = consent_status_at(consent_path, current_model, require_root_owner);
    let verdict = mux_authorization_verdict(
        consent.get("valid").and_then(|v| v.as_bool()) == Some(true),
        explicit_confirm,
        allow_explicit,
        &gate,
    );
    if verdict.get("ok").and_then(|v| v.as_bool()) == Some(true) {
        json!({
            "ok": true,
            "gate": gate,
            "consent": {"valid": true, "path": consent_path.to_string_lossy()},
        })
    } else {
        let mut v = verdict;
        if let Some(obj) = v.as_object_mut() {
            obj.insert("consent".into(), json!({"valid": false, "path": consent_path.to_string_lossy(), "reason": consent.get("reason")}));
        }
        v
    }
}

/// Executa a troca já autorizada (root). Mantém o comportamento da v0.4.3:
/// systemd-run --scope quando há systemd, logs em /var/log/asus-tuf-mux e
/// reaplicação do brilho do modo de destino. Só liga ASUSTUF_MUX_OPT_IN aqui,
/// depois do consentimento e do gate.
pub fn execute_mux_switch(root: &Path, target: &str) -> Value {
    if target != "dgpu" && target != "igpu" {
        return json!({"ok": false, "error": format!("alvo invalido: {target}")});
    }
    let _switch_lock = match acquire_mux_switch_lock_at(
        Path::new(MUX_SWITCH_LOCK_PATH),
        MUX_SWITCH_LOCK_TIMEOUT,
    ) {
        Ok(f) => f,
        Err(e) => {
            return json!({
                "ok": false,
                "code": "MUX_BUSY",
                "error": e,
                "target": target,
            });
        }
    };
    let script = driver_root_trusted(root).join("bin/asustuf-mux-switch");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let logdir = PathBuf::from("/var/log/asus-tuf-mux");
    let _ = fs::create_dir_all(&logdir);
    let ts = now_epoch();
    let logf = logdir.join(format!("helper-switch-{ts}-{target}.log"));
    let unit = format!("asustuf-mux-h-{target}-{ts}-{}", std::process::id());
    let logf_s = logf.to_string_lossy().to_string();
    let script_s = script.to_string_lossy().to_string();
    let brightness_tool = root.join("bin/asustuf-brightness");
    let brightness_tool_s = brightness_tool.to_string_lossy().to_string();
    let unit_arg = format!("--unit={unit}");
    let systemd_ok = Path::new("/run/systemd/system").is_dir();
    let (rc, out, err) = if systemd_ok {
        cmd_output(
            "systemd-run",
            &[
                "--scope",
                "--quiet",
                "--collect",
                &unit_arg,
                "--setenv=CHILD=1",
                "--setenv=ASUSTUF_MUX_OPT_IN=1",
                &format!("--setenv=MUX_SELF={script_s}"),
                &format!("--setenv=LOGF={logf_s}"),
                &format!("--setenv=ASUSTUF_BRIGHTNESS_TOOL={brightness_tool_s}"),
                "/bin/sh",
                &script_s,
                target,
                "full",
            ],
        )
    } else {
        cmd_output_env(
            "/bin/sh",
            &[&script_s, target, "full"],
            &[
                ("CHILD", "1"),
                ("ASUSTUF_MUX_OPT_IN", "1"),
                ("MUX_SELF", &script_s),
                ("LOGF", &logf_s),
                ("ASUSTUF_BRIGHTNESS_TOOL", &brightness_tool_s),
            ],
        )
    };
    let logtext = fs::read_to_string(&logf).unwrap_or_default();
    let panel_after = panel_mux_state();
    let expected = if target == "dgpu" { "dgpu" } else { "igpu" };
    let mut brightness_reapply = Value::Null;
    if rc == 0 && panel_after == expected {
        let btool = root.join("bin/asustuf-brightness");
        if btool.is_file() {
            thread::sleep(Duration::from_millis(1300));
            let (brc1, bout1, berr1) = cmd_output(
                btool.to_str().unwrap_or(""),
                &["target", target, "--apply", "--json"],
            );
            thread::sleep(Duration::from_millis(700));
            let (brc2, bout2, _berr2) = cmd_output(
                btool.to_str().unwrap_or(""),
                &["target", target, "--apply", "--json"],
            );
            brightness_reapply = json!({
                "first": {"rc": brc1, "out": bout1.trim(), "err": berr1.trim()},
                "second": {"rc": brc2, "out": bout2.trim()},
            });
        }
    }
    let panel = panel_mux_state();
    json!({
        "ok": rc == 0 && panel == expected,
        "rc": rc,
        "target": target,
        "panel_mux_after": panel,
        "panel_expected": expected,
        "brightness_reapply": brightness_reapply,
        "log": logf_s,
        "log_tail": tail(&logtext, 60),
        "stdout": out.trim(),
        "stderr": err.trim(),
    })
}

fn tail(s: &str, max_lines: usize) -> String {
    let lines: Vec<&str> = s.lines().collect();
    lines[lines.len().saturating_sub(max_lines)..].join("\n")
}

/// Entrada autorizada usada pelo helper e pelo agente. `allow_explicit` só é
/// verdadeiro no `mux switch --confirm-live-mux` do helper geral (admin).
pub fn mux_switch_authorized(
    root: &Path,
    target: &str,
    allow_explicit: bool,
    explicit_confirm: bool,
    require_root_owner: bool,
) -> Value {
    if target != "dgpu" && target != "igpu" {
        return json!({"ok": false, "error": format!("alvo invalido: {target} (use dgpu ou igpu)")});
    }
    let drv = driver_root_trusted(root);
    let model = live_model();
    let auth = check_authorization(
        root,
        &drv,
        Path::new(MUX_CONSENT_PATH),
        &model,
        allow_explicit,
        explicit_confirm,
        require_root_owner,
    );
    if auth.get("ok").and_then(|v| v.as_bool()) != Some(true) {
        return auth;
    }
    let mut out = execute_mux_switch(root, target);
    if let Some(obj) = out.as_object_mut() {
        obj.insert("mux_gate".into(), auth.get("gate").cloned().unwrap_or(Value::Null));
    }
    out
}

/// Ajuda interna para o helper continuar usando `driver_root` legado em
/// leituras; mantida apenas para compatibilidade de assinatura de imports.
#[allow(dead_code)]
pub fn legacy_driver_root(root: &Path) -> PathBuf {
    driver_root(root)
}

#[allow(dead_code)]
pub fn legacy_sha256(root: &Path) -> Option<String> {
    sha256_file(root)
}

#[derive(Debug, PartialEq)]
pub enum AgentCommand {
    Status,
    Switch(String),
    GpuModeSet(String),
    AutoMux(String),
}

/// Regra única de "precisa tocar no MUX" para `gpu-mode set`, compartilhada
/// entre o helper geral e o agente estreito.
pub fn gpu_mode_needs_mux(target: &str, panel_now: &str) -> bool {
    match target {
        "ultimate" => panel_now != "dgpu",
        "standard" | "eco" => panel_now == "dgpu",
        "optimized" => true,
        _ => false,
    }
}

/// Parser estrito do mux-agent: sem --root, sem flags extras, sem caminhos.
pub fn parse_agent_args(args: &[String]) -> Result<AgentCommand, Value> {
    match args {
        [a] if a == "status" => Ok(AgentCommand::Status),
        [a, b] if a == "switch" && (b == "dgpu" || b == "igpu") => Ok(AgentCommand::Switch(b.clone())),
        [a, b, c] if a == "gpu-mode"
            && b == "set"
            && matches!(c.as_str(), "ultimate" | "standard" | "eco" | "optimized") =>
        {
            Ok(AgentCommand::GpuModeSet(c.clone()))
        }
        [a, b] if a == "auto-mux" && (b == "dgpu" || b == "igpu") => Ok(AgentCommand::AutoMux(b.clone())),
        _ => Err(json!({
            "ok": false,
            "code": "MUX_AGENT_USAGE",
            "error": "uso restrito do asustuf-mux-agent: apenas 'status', 'switch dgpu|igpu', 'gpu-mode set ultimate|standard|eco|optimized' ou 'auto-mux dgpu|igpu' (sem --root, sem flags extras, sem outros subcomandos)",
            "usage": "asustuf-mux-agent status|switch <dgpu|igpu>|gpu-mode set <ultimate|standard|eco|optimized>|auto-mux <dgpu|igpu>",
        })),
    }
}

/// Precheck do agente estreito para `gpu-mode set`: sempre exige root (feito
/// no binário), modelo FX507VV exato e consentimento root-owned válido. Se a
/// regra `needs_mux` do helper indicar que haverá troca de painel (ou para
/// `optimized`, que sempre passa por auto-mux), exige também o gate completo
/// de compatibilidade/ABI antes de delegar ao helper geral.
pub fn agent_gpu_mode_precheck(root: &Path, target: &str, require_root_owner: bool) -> Value {
    if !matches!(target, "ultimate" | "standard" | "eco" | "optimized") {
        return json!({"ok": false, "code": "MUX_AGENT_USAGE", "error": format!("modo inválido: {target}")});
    }
    let model = live_model();
    if !model_is_fx507vv(&model) {
        return json!({
            "ok": false,
            "code": "MUX_GATE_FAILED",
            "error": format!("modo GPU recusado pelo gate: modelo '{}' não é FX507VV exato", model),
            "model": model,
            "model_supported": SUPPORTED_MUX_MODEL,
            "model_ok": false,
        });
    }
    let panel_now = panel_mux_state();
    let needs_mux = gpu_mode_needs_mux(target, panel_now);
    let drv = driver_root_trusted(root);
    if needs_mux {
        let auth = check_authorization(
            root,
            &drv,
            Path::new(MUX_CONSENT_PATH),
            &model,
            false,
            false,
            require_root_owner,
        );
        if auth.get("ok").and_then(|v| v.as_bool()) != Some(true) {
            return auth;
        }
        return json!({
            "ok": true,
            "needs_mux": true,
            "panel_mux": panel_now,
            "consent": auth.get("consent").cloned().unwrap_or(Value::Null),
            "mux_gate": auth.get("gate").cloned().unwrap_or(Value::Null),
        });
    }
    let consent = consent_status_at(Path::new(MUX_CONSENT_PATH), &model, require_root_owner);
    if consent.get("valid").and_then(|v| v.as_bool()) != Some(true) {
        return json!({
            "ok": false,
            "code": "MUX_CONSENT_REQUIRED",
            "error": "consentimento para operações de modo GPU/cardwire/política ausente. Ative uma vez com 'asustuf-helper mux consent enable' (pede admin).",
            "hint": "asustuf-helper mux consent enable",
            "needs_mux": false,
            "panel_mux": panel_now,
            "consent": consent,
        });
    }
    json!({
        "ok": true,
        "needs_mux": false,
        "panel_mux": panel_now,
        "consent": {"valid": true, "path": MUX_CONSENT_PATH},
    })
}

/// Precheck do agente estreito para `auto-mux dgpu|igpu`.
pub fn agent_auto_mux_precheck(root: &Path, target: &str, require_root_owner: bool) -> Value {
    if target != "dgpu" && target != "igpu" {
        return json!({"ok": false, "code": "MUX_AGENT_USAGE", "error": "uso: auto-mux <dgpu|igpu>"});
    }
    let drv = driver_root_trusted(root);
    let model = live_model();
    check_authorization(
        root,
        &drv,
        Path::new(MUX_CONSENT_PATH),
        &model,
        false,
        false,
        require_root_owner,
    )
}

pub fn agent_status(root: &Path, require_root_owner: bool) -> Value {
    let drv = driver_root_trusted(root);
    let model = live_model();
    let auth = check_authorization(
        root,
        &drv,
        Path::new(MUX_CONSENT_PATH),
        &model,
        false,
        false,
        require_root_owner,
    );
    if auth.get("ok").and_then(|v| v.as_bool()) != Some(true) {
        return auth;
    }
    json!({
        "ok": true,
        "consent": auth.get("consent").cloned().unwrap_or(Value::Null),
        "mux_gate": auth.get("gate").cloned().unwrap_or(Value::Null),
        "panel_mux": panel_mux_state(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_dir(tag: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "asustuf-mux-test-{tag}-{}-{}",
            std::process::id(),
            now_epoch()
        ));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        d
    }

    fn ok_gate() -> Value {
        gate_evaluate(
            "ASUS TUF Gaming F15 FX507VV_FX507VV",
            &json!({"available": true, "ok": true, "rc": 0}),
        )
    }

    fn bad_compat_gate() -> Value {
        gate_evaluate(
            "ASUS TUF Gaming F15 FX507VV_FX507VV",
            &json!({"available": true, "ok": false, "rc": 1}),
        )
    }

    #[test]
    fn modelo_fx507vv_exato() {
        assert!(model_is_fx507vv("FX507VV"));
        assert!(model_is_fx507vv("ASUS TUF Gaming F15 FX507VV_FX507VV"));
        assert!(model_is_fx507vv("  ASUS TUF Gaming F15 FX507VV  "));
        assert!(!model_is_fx507vv("FX507VU"));
        assert!(!model_is_fx507vv("FX507VV2"));
        assert!(!model_is_fx507vv("ASUS TUF Gaming F15 FX507VV-X"));
        assert!(!model_is_fx507vv(""));
        assert!(!model_is_fx507vv("FA507NV"));
    }

    #[test]
    fn gate_ok_e_falhas() {
        assert_eq!(ok_gate()["ok"], true);
        assert_eq!(bad_compat_gate()["ok"], false);
        let wrong = gate_evaluate(
            "ASUS TUF Gaming F15 FX507VU",
            &json!({"available": true, "ok": true, "rc": 0}),
        );
        assert_eq!(wrong["ok"], false);
        assert_eq!(wrong["model_ok"], false);
    }

    #[test]
    fn sem_consentimento_agente_recusa() {
        let v = mux_authorization_verdict(false, false, false, &ok_gate());
        assert_eq!(v["ok"], false);
        assert_eq!(v["code"], "MUX_CONSENT_REQUIRED");
        // helper geral sem flag e sem consentimento também recusa
        let v2 = mux_authorization_verdict(false, false, true, &ok_gate());
        assert_eq!(v2["ok"], false);
        // flag explícita só vale quando permitida (helper admin)
        let v3 = mux_authorization_verdict(false, true, true, &ok_gate());
        assert_eq!(v3["ok"], true);
        let v4 = mux_authorization_verdict(false, true, false, &ok_gate());
        assert_eq!(v4["ok"], false);
    }

    #[test]
    fn com_consentimento_modelo_e_compat_permite() {
        let v = mux_authorization_verdict(true, false, false, &ok_gate());
        assert_eq!(v["ok"], true);
    }

    #[test]
    fn modelo_errado_ou_compat_errada_recusam_mesmo_com_consentimento() {
        let wrong_model = gate_evaluate(
            "ASUS TUF Gaming F15 FX507VU",
            &json!({"available": true, "ok": true, "rc": 0}),
        );
        let v = mux_authorization_verdict(true, false, false, &wrong_model);
        assert_eq!(v["ok"], false);
        assert_eq!(v["code"], "MUX_GATE_FAILED");
        let v2 = mux_authorization_verdict(true, false, false, &bad_compat_gate());
        assert_eq!(v2["ok"], false);
        assert_eq!(v2["code"], "MUX_GATE_FAILED");
    }

    #[test]
    fn consentimento_roundtrip_disable_bloqueia() {
        let d = temp_dir("consent");
        let path = d.join("mux-consent.json");
        let model = "ASUS TUF Gaming F15 FX507VV_FX507VV";
        let st0 = consent_status_at(&path, model, false);
        assert_eq!(st0["valid"], false);
        let en = consent_enable_at(&path, model).unwrap();
        assert_eq!(en["enabled"], true);
        let st1 = consent_status_at(&path, model, false);
        assert_eq!(st1["valid"], true);
        assert_eq!(st1["consent"]["model"], model);
        assert!(st1["consent"]["timestamp"].as_u64().unwrap() > 0);
        // outro modelo não aceita o consentimento
        assert_eq!(consent_status_at(&path, "FX507VU", false)["valid"], false);
        let dis = consent_disable_at(&path).unwrap();
        assert_eq!(dis["enabled"], false);
        assert_eq!(consent_status_at(&path, model, false)["valid"], false);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn agente_rejeita_root_e_flags_extras() {
        let ok_status = parse_agent_args(&["status".to_string()]);
        assert_eq!(ok_status, Ok(AgentCommand::Status));
        let ok_dgpu = parse_agent_args(&["switch".to_string(), "dgpu".to_string()]);
        assert_eq!(ok_dgpu, Ok(AgentCommand::Switch("dgpu".to_string())));
        assert!(parse_agent_args(&["switch".to_string(), "igpu".to_string()]).is_ok());
        for mode in ["ultimate", "standard", "eco", "optimized"] {
            assert_eq!(
                parse_agent_args(&["gpu-mode".to_string(), "set".to_string(), mode.to_string()]),
                Ok(AgentCommand::GpuModeSet(mode.to_string()))
            );
        }
        assert_eq!(
            parse_agent_args(&["auto-mux".to_string(), "dgpu".to_string()]),
            Ok(AgentCommand::AutoMux("dgpu".to_string()))
        );
        assert_eq!(
            parse_agent_args(&["auto-mux".to_string(), "igpu".to_string()]),
            Ok(AgentCommand::AutoMux("igpu".to_string()))
        );
        assert!(parse_agent_args(&[
            "--root".to_string(),
            "/tmp".to_string(),
            "switch".to_string(),
            "dgpu".to_string()
        ])
        .is_err());
        assert!(parse_agent_args(&[
            "switch".to_string(),
            "dgpu".to_string(),
            "--confirm-live-mux".to_string()
        ])
        .is_err());
        assert!(parse_agent_args(&["switch".to_string(), "auto".to_string()]).is_err());
        assert!(parse_agent_args(&["consent".to_string(), "enable".to_string()]).is_err());
        assert!(parse_agent_args(&["status".to_string(), "extra".to_string()]).is_err());
        assert!(parse_agent_args(&["gpu-mode".to_string(), "set".to_string()]).is_err());
        assert!(parse_agent_args(&[
            "gpu-mode".to_string(),
            "set".to_string(),
            "balanced".to_string()
        ])
        .is_err());
        assert!(parse_agent_args(&[
            "gpu-mode".to_string(),
            "set".to_string(),
            "ultimate".to_string(),
            "--force".to_string()
        ])
        .is_err());
        assert!(parse_agent_args(&[
            "--root".to_string(),
            "/tmp".to_string(),
            "gpu-mode".to_string(),
            "set".to_string(),
            "optimized".to_string()
        ])
        .is_err());
        assert!(parse_agent_args(&["auto-mux".to_string(), "auto".to_string()]).is_err());
        assert!(parse_agent_args(&[
            "auto-mux".to_string(),
            "dgpu".to_string(),
            "extra".to_string()
        ])
        .is_err());
        assert!(parse_agent_args(&[]).is_err());
    }

    #[test]
    fn gate_fail_closed_sem_compat_mesmo_com_abi_igual() {
        let model = "ASUS TUF Gaming F15 FX507VV_FX507VV";
        let absent = json!({
            "available": false,
            "ok": false,
            "rc": 127,
            "error": "driver/bin/asustuf-mux-compat ausente"
        });
        let g = gate_evaluate(model, &absent);
        assert_eq!(g["ok"], false);
        assert_eq!(g["compat_ok"], false);
        // Formato inesperado/legado com ok=true sem available/rc também não libera.
        let bogus = json!({"available": false, "ok": true, "skipped": "ausente"});
        assert_eq!(gate_evaluate(model, &bogus)["ok"], false);
        assert_eq!(
            gate_evaluate(model, &json!({"available": true, "ok": true, "rc": 0}))["ok"],
            true
        );
        // compat_assert em raiz temporária sem script é fail-closed.
        let d = temp_dir("compat-ausente");
        let drv = d.join("driver");
        fs::create_dir_all(drv.join("kernel")).unwrap();
        // ABI do módulo artificial igual à versão NVIDIA atual (quando legível);
        // ainda assim o gate tem de recusar sem o compat assert rc=0.
        let nv = nvidia_driver_version().unwrap_or_else(|| "000.00".into());
        fs::write(
            drv.join("kernel/asustufmux.c"),
            format!("#define ASUSTUFMUX_ABI_VERSION \"{nv}\"\n"),
        )
        .unwrap();
        let asserted = compat_assert(&drv);
        assert_eq!(asserted["available"], false);
        assert_eq!(asserted["ok"], false);
        let live = gate_check_live(&d, &drv, model);
        assert_eq!(live["ok"], false);
        assert_eq!(live["compat_ok"], false);
        assert_eq!(live["model_ok"], true);
        // Mesmo que alguém injete um compat "skipped ok=true", segue recusado.
        assert_eq!(
            gate_evaluate(model, &json!({"available": false, "ok": true, "skipped": "x"}))["ok"],
            false
        );
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn gpu_mode_needs_mux_coincide_com_helper() {
        assert_eq!(gpu_mode_needs_mux("ultimate", "igpu"), true);
        assert_eq!(gpu_mode_needs_mux("ultimate", "dgpu"), false);
        assert_eq!(gpu_mode_needs_mux("standard", "dgpu"), true);
        assert_eq!(gpu_mode_needs_mux("standard", "igpu"), false);
        assert_eq!(gpu_mode_needs_mux("eco", "dgpu"), true);
        assert_eq!(gpu_mode_needs_mux("eco", "igpu"), false);
        assert_eq!(gpu_mode_needs_mux("optimized", "igpu"), true);
        assert_eq!(gpu_mode_needs_mux("optimized", "dgpu"), true);
        assert_eq!(gpu_mode_needs_mux("invalid", "dgpu"), false);
    }

    #[test]
    fn lock_de_troca_serializa_e_libera_ao_soltar() {
        let d = temp_dir("switch-lock");
        let path = d.join("switch.lock");
        let first = acquire_mux_switch_lock_at(&path, Duration::from_millis(200)).unwrap();
        // Segunda aquisição não pode entrar enquanto o primeiro fd segura o lock.
        let blocked = acquire_mux_switch_lock_at(&path, Duration::from_millis(250));
        assert!(blocked.is_err());
        assert!(blocked.unwrap_err().contains("outra troca de MUX"));
        // Outra thread espera e só adquire depois que o primeiro solta.
        let path2 = path.clone();
        let handle = thread::spawn(move || {
            let started = Instant::now();
            let lock = acquire_mux_switch_lock_at(&path2, Duration::from_secs(2)).unwrap();
            drop(lock);
            started.elapsed()
        });
        thread::sleep(Duration::from_millis(250));
        drop(first);
        let waited = handle.join().unwrap();
        assert!(waited >= Duration::from_millis(200));
        // Depois de liberado, adquire normalmente e o conteúdo registra o pid.
        let again = acquire_mux_switch_lock_at(&path, Duration::from_millis(500)).unwrap();
        drop(again);
        let text = fs::read_to_string(&path).unwrap();
        assert!(text.contains("pid="));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn regra_polkit_nao_libera_helper_geral_nem_root_arbitrario() {
        let rules = include_str!("../../packaging/50-asustuf-helper.rules");
        assert!(rules.contains("org.freedesktop.policykit.exec"));
        assert!(rules.contains("AUTH_ADMIN_KEEP"));
        assert!(rules.contains("asustuf-mux-agent"));
        // O bloco do agente só retorna YES para comandos exatos; o resto do
        // arquivo não pode conter liberação genérica do helper.
        assert!(!rules.contains("return polkit.Result.YES;\n    }\n});"));
        assert!(!rules.contains("--root"));
        assert!(rules.contains("commandLine === ap + \" status\""));
        assert!(rules.contains("commandLine === ap + \" switch dgpu\""));
        assert!(rules.contains("commandLine === ap + \" switch igpu\""));
        assert!(rules.contains("commandLine === ap + \" gpu-mode set ultimate\""));
        assert!(rules.contains("commandLine === ap + \" gpu-mode set standard\""));
        assert!(rules.contains("commandLine === ap + \" gpu-mode set eco\""));
        assert!(rules.contains("commandLine === ap + \" gpu-mode set optimized\""));
        assert!(rules.contains("commandLine === ap + \" auto-mux dgpu\""));
        assert!(rules.contains("commandLine === ap + \" auto-mux igpu\""));
        assert!(!rules.contains("--root"));
        assert!(rules.contains("subject.isInGroup(\"wheel\")"));
    }
}
