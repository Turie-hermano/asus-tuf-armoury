//! asustuf-helper - helper privilegiado (root) da central ASUS TUF.
//!
//! Uso:
//!   asustuf-helper [--root DIR] status
//!   asustuf-helper [--root DIR] selftest
//!   asustuf-helper [--root DIR] wake-check
//!   asustuf-helper [--root DIR] mux preflight|status|switch <dgpu|igpu>
//!   asustuf-helper [--root DIR] brightness status|record|set|apply
//!   asustuf-helper [--root DIR] keyboard-rgb status|set ...|apply-saved|brightness
//!   asustuf-helper [--root DIR] cpu-cores status|set --p N --e M
//!   asustuf-helper [--root DIR] eco-refresh status|enable|disable
//!   asustuf-helper [--root DIR] modern-standby status|enable [--delay-min N]|disable
//!   asustuf-helper [--root DIR] power-sync status|enable|disable
//!   asustuf-helper [--root DIR] manual status|apply ...|reset
//!   asustuf-helper [--root DIR] shortcut status|enable|disable
//!   asustuf-helper [--root DIR] cardwire start|stop|status|set <integrated|hybrid>
//!   asustuf-helper [--root DIR] eco status|enable [--dry-run]|disable [--dry-run]
//!   asustuf-helper [--root DIR] gpu-mode status|set <ultimate|standard|eco|optimized>|auto-mux <dgpu|igpu>
//!   asustuf-helper [--root DIR] policy auto status|enable [--dry-run]|disable [--dry-run]
//!   asustuf-helper [--root DIR] policy (--dry-run|--execute) [--simulate-ac auto|1|0]
//!
//! Todas as saídas são JSON.  Mutações exigem root; leitura funciona como usuário.
//! O helper nunca chama ACPI/EC bruto: MUX vai pelo RM via asustuf-mux-switch,
//! bloqueio da dGPU vai pelo cardwire (eBPF) e perfil térmico via asusctl/asusd.

use asustuf_core::*;
use serde_json::{json, Value};
use std::env;
use std::fs;
use std::fs::OpenOptions;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::io::AsRawFd;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::thread;
use std::time::{Duration, Instant};

fn is_root() -> bool {
    // geteuid sem libc: /proc/self/status "Uid:"
    fs::read_to_string("/proc/self/status")
        .ok()
        .and_then(|s| {
            s.lines()
                .find(|l| l.starts_with("Uid:"))
                .and_then(|l| l.split_whitespace().nth(1))
                .and_then(|v| v.parse::<u32>().ok())
        })
        .unwrap_or(1)
        == 0
}

fn need_root(cmd: &str) -> Result<(), Value> {
    if is_root() {
        Ok(())
    } else {
        Err(json!({"ok": false, "error": format!("'{cmd}' exige root (use sudo)")}))
    }
}

/// O binário `asustuf-admin` é a via autenticada (pkexec pede senha, pois a
/// regra polkit cobre somente `asustuf-helper`). O helper comum nunca aceita
/// comandos destrutivos quando chamado por pkexec.
fn invoked_as_admin() -> bool {
    env::args_os()
        .next()
        .and_then(|a| {
            Path::new(&a)
                .file_name()
                .and_then(|n| n.to_str())
                .map(|n| n == "asustuf-admin")
        })
        .unwrap_or(false)
}

fn admin_authorized() -> bool {
    if invoked_as_admin() {
        return true;
    }
    // Serviços systemd/root diretos (sem pkexec) podem usar o helper;
    // chamadas via pkexec para o helper comum não podem.
    env::var_os("PKEXEC_UID").is_none()
}

fn is_admin_command(cmd: &str, rest: &[&str]) -> bool {
    match cmd {
        "mux" => rest.first().copied() == Some("switch"),
        "gpu-mode" => rest.first().copied() == Some("set"),
        "eco" => matches!(rest.first().copied(), Some("enable") | Some("disable") | Some("apply-boot-profile")),
        "manual" => matches!(rest.first().copied(), Some("apply") | Some("reset")),
        "modern-standby" => matches!(rest.first().copied(), Some("enable") | Some("disable")),
        "policy" => {
            if rest.first().copied() == Some("auto") {
                matches!(rest.get(1).copied(), Some("enable") | Some("disable"))
            } else {
                rest.iter().any(|a| *a == "--execute")
            }
        }
        "power-sync" => matches!(rest.first().copied(), Some("enable") | Some("disable")),
        "cardwire" => matches!(rest.first().copied(), Some("start") | Some("stop") | Some("set")),
        "keyboard-rgb" => rest.iter().any(|a| *a == "--persist"),
        _ => false,
    }
}

fn valid_u64(s: &str, min: u64, max: u64) -> bool {
    s.parse::<u64>().map(|n| n >= min && n <= max).unwrap_or(false)
}

fn valid_csv8(s: &str, min: i64, max: i64) -> bool {
    let parts: Vec<&str> = s.split(',').collect();
    if parts.len() != 8 {
        return false;
    }
    parts.iter().all(|p| p.trim().parse::<i64>().map(|n| n >= min && n <= max).unwrap_or(false))
}

fn valid_manual_apply_args(rest: &[&str]) -> bool {
    // manual apply --pl1 N --pl2 N --boost N --temp N --cpu-temps CSV --cpu-pwm CSV
    // --cpu-enabled bool --gpu-temps CSV --gpu-pwm CSV --gpu-enabled bool
    if rest.len() != 21 || rest[0] != "apply" {
        return false;
    }
    let mut seen = std::collections::HashSet::new();
    let mut i = 1;
    while i + 1 < rest.len() {
        let flag = rest[i];
        let val = rest[i + 1];
        if !seen.insert(flag) {
            return false;
        }
        let ok = match flag {
            "--pl1" => valid_u64(val, 28, 135),
            "--pl2" => valid_u64(val, 28, 135),
            "--boost" => valid_u64(val, 5, 25),
            "--temp" => valid_u64(val, 75, 87),
            "--cpu-temps" | "--gpu-temps" => valid_csv8(val, 30, 100),
            "--cpu-pwm" | "--gpu-pwm" => valid_csv8(val, 0, 100),
            "--cpu-enabled" | "--gpu-enabled" => val == "true" || val == "false",
            _ => false,
        };
        if !ok {
            return false;
        }
        i += 2;
    }
    seen.len() == 10
}

/// Allowlist mínima da sessão administrativa: só comandos usados pela UI
/// (ou equivalentes de linha de comando), com argumentos estritamente
/// validados. Operações fora dela (ex.: keyboard-rgb --persist) exigem
/// autenticação individual via pkexec asustuf-admin.
fn is_session_command(cmd: &str, rest: &[&str]) -> bool {
    match cmd {
        "mux" => rest.len() == 2 && rest[0] == "switch" && matches!(rest[1], "dgpu" | "igpu"),
        "gpu-mode" => rest.len() == 2 && rest[0] == "set"
            && matches!(rest[1], "ultimate" | "standard" | "eco" | "optimized"),
        "eco" => {
            matches!(rest.first().copied(), Some("enable") | Some("disable"))
                && (rest.len() == 1 || (rest.len() == 2 && rest[1] == "--dry-run"))
        }
        "manual" => {
            (rest.len() == 1 && rest[0] == "reset") || valid_manual_apply_args(rest)
        }
        "modern-standby" => {
            matches!(rest.first().copied(), Some("enable") | Some("disable"))
                && (rest.len() == 1
                    || (rest.len() == 3 && rest[1] == "--delay-min" && valid_u64(rest[2], 5, 720)))
        }
        "policy" => {
            if rest.first().copied() == Some("auto") {
                matches!(rest.get(1).copied(), Some("enable") | Some("disable"))
                    && (rest.len() == 2 || (rest.len() == 3 && rest[2] == "--dry-run"))
            } else {
                rest.first().copied() == Some("--execute")
                    && (rest.len() == 1
                        || (rest.len() == 3
                            && rest[1] == "--simulate-ac"
                            && matches!(rest[2], "auto" | "1" | "0")))
            }
        }
        "power-sync" => rest.len() == 1 && matches!(rest[0], "enable" | "disable"),
        "cardwire" => match rest.first().copied() {
            Some("start") | Some("stop") => rest.len() == 1,
            Some("set") => rest.len() == 2 && matches!(rest[1], "integrated" | "hybrid"),
            _ => false,
        },
        _ => false,
    }
}

/// Comandos que escrevem hardware/configuração específica do modelo validado.
/// Leitura/status permanece permitida em qualquer máquina para diagnóstico.
fn requires_supported_model(cmd: &str, rest: &[&str]) -> bool {
    match cmd {
        "mux" => rest.first().copied() == Some("switch"),
        "gpu-mode" => matches!(rest.first().copied(), Some("set") | Some("auto-mux")),
        "brightness" => matches!(rest.first().copied(), Some("set") | Some("apply") | Some("record")),
        "keyboard-rgb" => matches!(rest.first().copied(), Some("set") | Some("apply-saved") | Some("brightness")),
        "cpu-cores" => rest.first().copied() == Some("set"),
        "eco-refresh" => matches!(rest.first().copied(), Some("enable") | Some("disable")),
        "modern-standby" => matches!(rest.first().copied(), Some("enable") | Some("disable")),
        "power-sync" => matches!(rest.first().copied(), Some("enable") | Some("disable")),
        "manual" => matches!(rest.first().copied(), Some("apply") | Some("reset")),
        "cardwire" => matches!(rest.first().copied(), Some("start") | Some("stop") | Some("set")),
        "profile" => rest.first().copied() == Some("set"),
        "eco" => matches!(rest.first().copied(), Some("enable") | Some("disable") | Some("apply-boot-profile")),
        "policy" => {
            (rest.first().copied() == Some("auto")
                && matches!(rest.get(1).copied(), Some("enable") | Some("disable")))
                || rest.iter().any(|a| *a == "--execute")
        }
        _ => false,
    }
}

const SESSION_MAX_SECS: u64 = 28800; // 8 h ou até o logout (BindsTo=user@UID.service)

fn current_uid() -> u32 {
    fs::read_to_string("/proc/self/status")
        .ok()
        .and_then(|s| {
            s.lines()
                .find(|l| l.starts_with("Uid:"))
                .and_then(|l| l.split_whitespace().nth(1))
                .and_then(|v| v.parse::<u32>().ok())
        })
        .unwrap_or(u32::MAX)
}

fn session_socket_path(uid: u32) -> String {
    format!("/run/asustuf-admin-{uid}.sock")
}

fn gid_for_uid(uid: u32) -> Option<u32> {
    let passwd = fs::read_to_string("/etc/passwd").ok()?;
    for line in passwd.lines() {
        let fields: Vec<&str> = line.split(':').collect();
        if fields.len() >= 4 && fields[2].parse::<u32>().ok() == Some(uid) {
            return fields[3].parse::<u32>().ok();
        }
    }
    None
}

fn secure_socket_for_user(socket: &str, uid: u32) -> bool {
    if let Some(gid) = gid_for_uid(uid) {
        if let Ok(cpath) = std::ffi::CString::new(socket) {
            let rc = unsafe { libc::chown(cpath.as_ptr(), uid, gid) };
            if rc == 0 {
                let _ = fs::set_permissions(socket, fs::Permissions::from_mode(0o600));
                return true;
            }
        }
    }
    // Fallback seguro: mantém 0666 (peer UID ainda é verificado) somente se
    // não foi possível descobrir o gid; nunca deixa o socket sem checagem.
    let _ = fs::set_permissions(socket, fs::Permissions::from_mode(0o666));
    false
}

#[cfg(target_os = "linux")]
fn peer_uid(stream: &UnixStream) -> Option<u32> {
    let mut cred = libc::ucred { pid: 0, uid: 0, gid: 0 };
    let mut len = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    let rc = unsafe {
        libc::getsockopt(
            stream.as_raw_fd(),
            libc::SOL_SOCKET,
            libc::SO_PEERCRED,
            &mut cred as *mut _ as *mut libc::c_void,
            &mut len,
        )
    };
    if rc == 0 { Some(cred.uid) } else { None }
}

fn admin_usage_error() -> Value {
    json!({
        "ok": false,
        "requires_auth": true,
        "session_unavailable": true,
        "error": "sessão administrativa não ativa; autentique com pkexec asustuf-admin ...",
    })
}

/// Cliente executado como usuário: envia o comando administrativo ao daemon
/// root da sessão (socket Unix) e imprime a resposta JSON. Sem senha enquanto
/// a sessão autenticada estiver ativa.
fn session_client(raw_args: &[String]) -> Value {
    let mut filtered: Vec<&str> = Vec::new();
    let mut i = 1;
    while i < raw_args.len() {
        if raw_args[i] == "--root" && i + 1 < raw_args.len() {
            i += 2;
            continue;
        }
        filtered.push(&raw_args[i]);
        i += 1;
    }
    if filtered.is_empty() {
        return admin_usage_error();
    }
    let cmd = filtered[0];
    let rest = &filtered[1..];
    if !is_admin_command(cmd, rest) {
        return json!({"ok": false, "error": "comando não é administrativo; use asustuf-helper"});
    }
    if !is_session_command(cmd, rest) {
        return json!({
            "ok": false,
            "requires_auth": true,
            "session_unavailable": true,
            "error": "comando fora da allowlist da sessão; exige autenticação individual via pkexec asustuf-admin",
        });
    }
    let uid = current_uid();
    let socket = session_socket_path(uid);
    let mut stream = match UnixStream::connect(&socket) {
        Ok(s) => s,
        Err(_) => return admin_usage_error(),
    };
    let _ = stream.set_read_timeout(Some(Duration::from_secs(300)));
    let _ = stream.set_write_timeout(Some(Duration::from_secs(15)));
    let req = json!({"args": filtered});
    if stream.write_all(format!("{req}\n").as_bytes()).is_err() {
        return admin_usage_error();
    }
    let mut line = String::new();
    let mut reader = BufReader::new(stream);
    if reader.read_line(&mut line).is_err() || line.trim().is_empty() {
        return json!({"ok": false, "error": "sessão administrativa não respondeu"});
    }
    serde_json::from_str::<Value>(line.trim()).unwrap_or_else(|e| {
        json!({"ok": false, "error": format!("resposta inválida da sessão administrativa: {e}")})
    })
}

fn execute_session_request(root: &Path, line: &str) -> Value {
    let doc: Value = match serde_json::from_str(line) {
        Ok(v) => v,
        Err(e) => return json!({"ok": false, "error": format!("JSON inválido: {e}")}),
    };
    let arr = match doc.get("args").and_then(|v| v.as_array()) {
        Some(a) if !a.is_empty() => a,
        _ => return json!({"ok": false, "error": "args ausente"}),
    };
    let mut owned: Vec<String> = Vec::new();
    for v in arr {
        match v.as_str() {
            Some(s) => owned.push(s.to_string()),
            None => return json!({"ok": false, "error": "argumento não textual"}),
        }
    }
    let refs: Vec<&str> = owned.iter().map(|s| s.as_str()).collect();
    let cmd = refs[0];
    let rest = &refs[1..];
    if !is_admin_command(cmd, rest) || !is_session_command(cmd, rest) {
        return json!({"ok": false, "error": "comando ou argumentos não permitidos na sessão administrativa"});
    }
    dispatch_command(root, cmd, rest)
}

fn run_session_daemon(root: &Path, uid: u32, socket: &str, idle_secs: u64) -> i32 {
    let _ = fs::remove_file(socket);
    let listener = match UnixListener::bind(socket) {
        Ok(l) => l,
        Err(e) => {
            eprintln!("falha ao criar socket {socket}: {e}");
            return 1;
        }
    };
    secure_socket_for_user(socket, uid);
    let _ = listener.set_nonblocking(true);
    let started = Instant::now();
    let mut last = Instant::now();
    loop {
        if last.elapsed().as_secs() >= idle_secs || started.elapsed().as_secs() >= SESSION_MAX_SECS {
            break;
        }
        match listener.accept() {
            Ok((mut stream, _)) => {
                last = Instant::now();
                let _ = stream.set_read_timeout(Some(Duration::from_secs(10)));
                let _ = stream.set_write_timeout(Some(Duration::from_secs(60)));
                if peer_uid(&stream) != Some(uid) {
                    let resp = json!({"ok": false, "error": "uid não autorizado para esta sessão administrativa"});
                    let _ = stream.write_all(format!("{resp}\n").as_bytes());
                    continue;
                }
                let mut reader = match stream.try_clone() {
                    Ok(s) => BufReader::new(s),
                    Err(_) => continue,
                };
                let mut line = String::new();
                let _ = reader.read_line(&mut line);
                let resp = if line.trim().is_empty() {
                    json!({"ok": false, "error": "requisição vazia"})
                } else {
                    execute_session_request(root, line.trim())
                };
                last = Instant::now();
                let _ = stream.write_all(format!("{resp}\n").as_bytes());
            }
            Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                thread::sleep(Duration::from_millis(100));
            }
            Err(_) => {
                thread::sleep(Duration::from_millis(100));
            }
        }
    }
    let _ = fs::remove_file(socket);
    0
}

/// Após um comando administrativo autenticado via pkexec, inicia (uma vez)
/// um daemon root de sessão limitado ao UID autenticado e vinculado ao
/// user@UID.service (some no logout/reboot ou após 8h).
fn ensure_session_daemon() {
    let uid: u32 = match env::var("PKEXEC_UID").ok().and_then(|s| s.parse().ok()) {
        Some(u) if u > 0 => u,
        _ => return,
    };
    let socket = session_socket_path(uid);
    if UnixStream::connect(&socket).is_ok() {
        return;
    }
    let exe = match env::current_exe() {
        Ok(e) => e,
        Err(_) => return,
    };
    let exe_s = exe.to_string_lossy().to_string();
    let unit = format!("asustuf-admin-session-{uid}");
    let _ = cmd_output("systemctl", &["reset-failed", &unit]);
    let runtime = format!("--property=RuntimeMaxSec={SESSION_MAX_SECS}");
    let binds = format!("--property=BindsTo=user@{uid}.service");
    let after = format!("--property=After=user@{uid}.service");
    let unit_arg = format!("--unit={unit}");
    let uid_s = uid.to_string();
    let idle_s = SESSION_MAX_SECS.to_string();
    let _ = cmd_output(
        "systemd-run",
        &[
            "--quiet",
            "--collect",
            &unit_arg,
            &runtime,
            &binds,
            &after,
            "--property=NoNewPrivileges=yes",
            "--property=PrivateTmp=yes",
            "--property=ProtectHome=yes",
            "--property=ProtectSystem=strict",
            "--property=ReadWritePaths=/etc /var/lib /var/log /run",
            "--property=RestrictAddressFamilies=AF_UNIX AF_NETLINK",
            "--property=ProtectClock=yes",
            "--property=RestrictRealtime=yes",
            "--property=LockPersonality=yes",
            "--property=RestrictSUIDSGID=yes",
            "--property=SystemCallArchitectures=native",
            &exe_s,
            "__session-daemon",
            "--uid",
            &uid_s,
            "--socket",
            &socket,
            "--idle",
            &idle_s,
        ],
    );
    for _ in 0..60 {
        if UnixStream::connect(&socket).is_ok() {
            break;
        }
        thread::sleep(Duration::from_millis(50));
    }
}

fn tail(s: &str, max_lines: usize) -> String {
    let lines: Vec<&str> = s.lines().collect();
    lines[lines.len().saturating_sub(max_lines)..].join("\n")
}

fn mux_switch(root: &Path, target: &str) -> Value {
    if let Err(e) = need_root("mux switch") {
        return e;
    }
    // Defesa em profundidade: troca de MUX só roda com autorização explícita
    // (asustuf-admin/root direto) ou com o modo Otimizado (policy auto) já
    // habilitado pelo usuário; o helper seguro via pkexec não pode chamar.
    if !(invoked_as_admin() || env::var_os("PKEXEC_UID").is_none() || policy_auto_is_enabled(root)) {
        return json!({
            "ok": false,
            "requires_auth": true,
            "error": "troca de MUX exige autenticação de administrador (asustuf-admin via pkexec) ou o modo Otimizado habilitado",
        });
    }
    if target != "dgpu" && target != "igpu" {
        return json!({"ok": false, "error": format!("alvo invalido: {target}")});
    }
    let script = driver_root(root).join("bin/asustuf-mux-switch");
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
    // O opt-in do script de MUX só é repassado depois do gate de modelo e de
    // autorização (asustuf-admin/pkexec ou política Otimizado já habilitada).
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
    // O KWin/PowerDevil reaplica o brilho do output novo (eDP-2/eDP-1) alguns
    // instantes depois do hotplug, sobrescrevendo o valor do modo aplicado
    // dentro do script. Reaplica o brilho salvo do modo de destino depois que
    // o KWin/kscreen estabiliza, para manter os dois níveis (igpu/dgpu).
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

fn brightness_tool(root: &Path, args: &[&str]) -> Value {
    let script = root.join("bin/asustuf-brightness");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), args);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                v["stderr"] = Value::String(err.trim().to_string());
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"),
                         "stdout": out.trim(), "stderr": err.trim()}),
    }
}

fn brightness_cmd(root: &Path, rest: &[&str]) -> Value {
    let tool = root.join("bin/asustuf-brightness");
    if !tool.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", tool.display())});
    }
    match rest.first().copied() {
        Some("status") | None => brightness_tool(root, &["status", "--json"]),
        Some("record") => {
            if let Err(e) = need_root("brightness record") {
                return e;
            }
            let mode = rest.get(1).copied().unwrap_or("");
            brightness_tool(root, &["record", mode, "--json"])
        }
        Some("apply") => {
            if let Err(e) = need_root("brightness apply") {
                return e;
            }
            let pct = rest.get(1).copied().unwrap_or("");
            brightness_tool(root, &["apply", pct, "--json"])
        }
        Some("set") => {
            if let Err(e) = need_root("brightness set") {
                return e;
            }
            let mode = rest.get(1).copied().unwrap_or("");
            let pct = rest.get(2).copied().unwrap_or("");
            let mut args = vec!["set", mode, pct, "--json"];
            if rest.iter().any(|a| *a == "--apply") {
                args.push("--apply");
            }
            brightness_tool(root, &args)
        }
        _ => json!({"ok": false, "error": "uso: brightness status|record <igpu|dgpu>|set <igpu|dgpu> <pct> [--apply]|apply <pct>"}),
    }
}

fn power_sync_cmd(root: &Path, rest: &[&str]) -> Value {
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => policy_auto_status(root),
        "enable" => {
            let r = policy_auto_cmd(root, &["enable"]);
            if r["ok"] != true {
                return json!({"ok": false, "stage": "policy_auto_enable", "auto": r});
            }
            let applied = policy_execute(root, "auto");
            let ok = applied["ok"].as_bool().unwrap_or(false);
            json!({
                "ok": ok,
                "enabled": true,
                "auto": r,
                "applied": applied,
                "note": "Sincronização do modo de energia ativada e aplicada agora.",
            })
        }
        "disable" => {
            let r = policy_auto_cmd(root, &["disable"]);
            json!({"ok": r["ok"].as_bool().unwrap_or(false), "enabled": false, "auto": r})
        }
        other => json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "power-sync status|enable|disable"}),
    }
}

fn shortcut_cmd(rest: &[&str]) -> Value {
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => shortcut_state(),
        "enable" | "disable" => json!({
            "ok": false,
            "error": "A troca automática do atalho da Tecla AC (Launch 3) exige recarregar o KWin/relogar e ainda não foi validada neste ambiente. Use Configurações do Sistema → Atalhos Globais para atribuir a abertura do TUF Control; o atalho atual pertence ao ROG Control Center.",
            "state": shortcut_state(),
        }),
        other => json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "shortcut status|enable|disable"}),
    }
}

fn manual_read_attr(attr: &str) -> Option<String> {
    read_trim(format!("/sys/class/firmware-attributes/asus-armoury/attributes/{attr}/current_value"))
}

fn manual_snapshot_path() -> PathBuf {
    PathBuf::from("/var/lib/asustuf/manual-mode.json")
}

fn asusctl_success(rc: i32, out: &str, err: &str) -> bool {
    rc == 0 && !out.contains("Error:") && !err.contains("Error:")
}

fn manual_restore_values(vals: &Value) -> Vec<Value> {
    let mut res = Vec::new();
    for (k, v) in [
        ("ppt_pl1_spl", "pl1"),
        ("ppt_pl2_sppt", "pl2"),
        ("nv_dynamic_boost", "boost"),
        ("nv_temp_target", "temp"),
    ] {
        if let Some(n) = vals.get(v).and_then(|x| x.as_i64()) {
            let (rc, out, err) = cmd_output("asusctl", &["armoury", "set", k, &n.to_string()]);
            res.push(json!({"attr": k, "value": n, "ok": asusctl_success(rc, &out, &err), "stderr": err.trim(), "stdout": out.trim()}));
        }
    }
    res
}

fn manual_current_attrs() -> Value {
    json!({
        "pl1": manual_read_attr("ppt_pl1_spl").and_then(|s| s.parse::<i64>().ok()).unwrap_or(40),
        "pl2": manual_read_attr("ppt_pl2_sppt").and_then(|s| s.parse::<i64>().ok()).unwrap_or(70),
        "boost": manual_read_attr("nv_dynamic_boost").and_then(|s| s.parse::<i64>().ok()).unwrap_or(25),
        "temp": manual_read_attr("nv_temp_target").and_then(|s| s.parse::<i64>().ok()).unwrap_or(80),
    })
}

fn manual_csv_i64(s: &str) -> Vec<i64> {
    s.split(',').filter_map(|x| x.trim().parse::<i64>().ok()).collect()
}

fn manual_curve_pwm(pcts: &[i64]) -> Vec<i64> {
    pcts.iter().map(|p| ((*p).clamp(0, 100) as f64 * 255.0 / 100.0).round() as i64).collect()
}

fn manual_curve_pcts(raw_curve: &Value) -> Value {
    let pwm: Vec<i64> = raw_curve.get("pwm").and_then(|v| v.as_array()).map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
    let temps: Vec<i64> = raw_curve.get("temp").and_then(|v| v.as_array()).map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
    let pcts: Vec<i64> = pwm.iter().map(|p| ((*p as f64) * 100.0 / 255.0).round() as i64).collect();
    json!({
        "enabled": raw_curve.get("enabled").and_then(|v| v.as_bool()).unwrap_or(false),
        "temps": temps,
        "pcts": pcts,
    })
}

fn manual_curves_to_pct(raw_curves: &Value) -> Value {
    json!({
        "cpu": manual_curve_pcts(&raw_curves["cpu"]),
        "gpu": manual_curve_pcts(&raw_curves["gpu"]),
    })
}

fn manual_validate_curve(label: &str, temps: &[i64], pcts: &[i64]) -> Result<(), String> {
    if temps.len() != 8 || pcts.len() != 8 {
        return Err(format!("{label}: a curva precisa ter exatamente 8 pontos"));
    }
    let mut prev_t = -1i64;
    let mut prev_p = -1i64;
    for i in 0..8 {
        if !(30..=100).contains(&temps[i]) {
            return Err(format!("{label} ponto {}: temperatura fora da faixa 30–100 °C", i + 1));
        }
        if !(0..=100).contains(&pcts[i]) {
            return Err(format!("{label} ponto {}: ventoinha fora da faixa 0–100%", i + 1));
        }
        if temps[i] < prev_t {
            return Err(format!("{label}: as temperaturas dos pontos não podem diminuir"));
        }
        if pcts[i] < prev_p {
            return Err(format!("{label}: a velocidade da ventoinha não pode diminuir quando a temperatura sobe"));
        }
        prev_t = temps[i];
        prev_p = pcts[i];
    }
    if pcts[7] != 100 {
        return Err(format!("{label}: o último ponto deve estar em 100%"));
    }
    Ok(())
}

fn manual_apply_curve_raw(profile: &str, fan: &str, temps: &[i64], pwm: &[i64], enabled: bool) -> Value {
    let data = temps.iter().zip(pwm.iter()).map(|(t, p)| format!("{t}c:{p}")).collect::<Vec<_>>().join(",");
    let (rc1, o1, e1) = cmd_output("asusctl", &["fan-curve", "--mod-profile", profile, "--fan", fan, "--data", &data]);
    thread::sleep(Duration::from_millis(180));
    let en_s = if enabled { "true" } else { "false" };
    let (rc2, o2, e2) = cmd_output("asusctl", &["fan-curve", "--mod-profile", profile, "--fan", fan, "--enable-fan-curve", en_s]);
    json!({
        "ok": asusctl_success(rc1, &o1, &e1) && asusctl_success(rc2, &o2, &e2),
        "fan": fan,
        "data": data,
        "pwm": pwm,
        "temps": temps,
        "enabled": enabled,
        "rc_data": rc1,
        "rc_enable": rc2,
        "stdout": o1.trim(),
        "stderr": e1.trim(),
        "stdout_enable": o2.trim(),
        "stderr_enable": e2.trim(),
    })
}

fn manual_apply_curve_pct(profile: &str, fan: &str, temps: &[i64], pcts: &[i64], enabled: bool) -> Value {
    let pwm = manual_curve_pwm(pcts);
    let mut r = manual_apply_curve_raw(profile, fan, temps, &pwm, enabled);
    r["pcts"] = json!(pcts);
    r
}

fn manual_restore_previous(profile: &str, previous: &Value) -> (Vec<Value>, Vec<Value>) {
    let mut ares = Vec::new();
    if let Some(attrs) = previous.get("attrs") {
        if attrs.is_object() {
            ares = manual_restore_values(attrs);
        }
    }
    let mut cres = Vec::new();
    if let Some(curves) = previous.get("curves") {
        for fan in ["cpu", "gpu"] {
            let fc = &curves[fan];
            let temps: Vec<i64> = fc.get("temp").and_then(|v| v.as_array()).map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
            let pwm: Vec<i64> = fc.get("pwm").and_then(|v| v.as_array()).map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
            let en = fc.get("enabled").and_then(|v| v.as_bool()).unwrap_or(false);
            if temps.len() == 8 && pwm.len() == 8 {
                cres.push(manual_apply_curve_raw(profile, fan, &temps, &pwm, en));
            }
        }
    }
    (ares, cres)
}

fn manual_tuning_set(enabled: bool) -> Value {
    let (rc, out, err) = cmd_output("asusctl", &["profile", "tuning", if enabled { "true" } else { "false" }]);
    json!({"ok": rc == 0, "enabled": enabled, "rc": rc, "stdout": out.trim(), "stderr": err.trim()})
}

fn manual_state_load_v2(path: &Path) -> Value {
    let raw = fs::read_to_string(path).ok().and_then(|s| serde_json::from_str::<Value>(&s).ok());
    match raw {
        Some(v) if v.get("profiles").is_some() => v,
        Some(v) if v.get("active").and_then(|x| x.as_bool()).unwrap_or(false) => {
            // Migra o estado legado (v1, global) para um bloco do perfil atual.
            let cur = canonical_profile();
            let old_vals = v.get("values").cloned().unwrap_or(Value::Null);
            let old_prev = v.get("previous").cloned().unwrap_or(Value::Null);
            let mut prev_attrs = old_prev.clone();
            if !prev_attrs.is_object() {
                prev_attrs = manual_current_attrs();
            }
            let raw_cur = fan_curves_for_profile(&cur);
            let prev_curves = if raw_cur["ok"] == true { raw_cur["curves"].clone() } else { Value::Null };
            let curves = if raw_cur["ok"] == true { manual_curves_to_pct(&raw_cur["curves"]) } else { Value::Null };
            let mut profiles = serde_json::Map::new();
            profiles.insert(cur.clone(), json!({
                "active": true,
                "values": old_vals,
                "curves": curves,
                "previous": {"attrs": prev_attrs, "curves": prev_curves},
                "updated_epoch": now_epoch(),
            }));
            json!({"version": 2, "profiles": Value::Object(profiles)})
        }
        _ => json!({"version": 2, "profiles": {}}),
    }
}

fn manual_mode_cmd(rest: &[&str]) -> Value {
    let path = manual_snapshot_path();
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => manual_mode_state(),
        "apply" => {
            if let Err(e) = need_root("manual apply") {
                return e;
            }
            let profile = canonical_profile();
            let mut state = manual_state_load_v2(&path);
            if !state["profiles"].is_object() {
                state["profiles"] = json!({});
            }
            let existing = state["profiles"].get(&profile).cloned().unwrap_or(Value::Null);
            let existing_active = existing.get("active").and_then(|v| v.as_bool()).unwrap_or(false);
            let current_attrs = manual_current_attrs();
            let raw_cur = fan_curves_for_profile(&profile);
            if raw_cur["ok"] != true {
                return json!({"ok": false, "error": format!("não foi possível ler as curvas de ventoinha do perfil {profile}"), "detail": raw_cur});
            }
            let current_curves = manual_curves_to_pct(&raw_cur["curves"]);

            let mut pl1 = existing_active.then(|| existing["values"]["pl1"].as_i64()).flatten()
                .or_else(|| current_attrs["pl1"].as_i64()).unwrap_or(40);
            let mut pl2 = existing_active.then(|| existing["values"]["pl2"].as_i64()).flatten()
                .or_else(|| current_attrs["pl2"].as_i64()).unwrap_or(70);
            let mut boost = existing_active.then(|| existing["values"]["boost"].as_i64()).flatten()
                .or_else(|| current_attrs["boost"].as_i64()).unwrap_or(25);
            let mut temp = existing_active.then(|| existing["values"]["temp"].as_i64()).flatten()
                .or_else(|| current_attrs["temp"].as_i64()).unwrap_or(80);

            let pick_curve = |fan: &str| -> Value {
                if existing_active {
                    let c = &existing["curves"][fan];
                    if c.get("temps").and_then(|v| v.as_array()).map(|a| a.len() == 8).unwrap_or(false)
                        && c.get("pcts").and_then(|v| v.as_array()).map(|a| a.len() == 8).unwrap_or(false) {
                        return c.clone();
                    }
                }
                current_curves[fan].clone()
            };
            let mut cpu_curve = pick_curve("cpu");
            let mut gpu_curve = pick_curve("gpu");
            let mut cpu_t_override: Option<Vec<i64>> = None;
            let mut cpu_p_override: Option<Vec<i64>> = None;
            let mut cpu_en_override: Option<bool> = None;
            let mut gpu_t_override: Option<Vec<i64>> = None;
            let mut gpu_p_override: Option<Vec<i64>> = None;
            let mut gpu_en_override: Option<bool> = None;

            let mut i = 1;
            while i < rest.len() {
                if i + 1 >= rest.len() { break; }
                let val = rest[i + 1];
                match rest[i] {
                    "--pl1" => if let Ok(v) = val.parse::<i64>() { pl1 = v; },
                    "--pl2" => if let Ok(v) = val.parse::<i64>() { pl2 = v; },
                    "--boost" => if let Ok(v) = val.parse::<i64>() { boost = v; },
                    "--temp" => if let Ok(v) = val.parse::<i64>() { temp = v; },
                    "--cpu-temps" => cpu_t_override = Some(manual_csv_i64(val)),
                    "--cpu-pwm" => cpu_p_override = Some(manual_csv_i64(val)),
                    "--cpu-enabled" => cpu_en_override = Some(val == "true" || val == "1"),
                    "--gpu-temps" => gpu_t_override = Some(manual_csv_i64(val)),
                    "--gpu-pwm" => gpu_p_override = Some(manual_csv_i64(val)),
                    "--gpu-enabled" => gpu_en_override = Some(val == "true" || val == "1"),
                    _ => {}
                }
                i += 2;
            }
            if !(28..=135).contains(&pl1) || !(28..=135).contains(&pl2) {
                return json!({"ok": false, "error": "PL1/PL2 devem ficar entre 28 e 135 W"});
            }
            if !(5..=25).contains(&boost) {
                return json!({"ok": false, "error": "Dynamic Boost deve ficar entre 5 e 25 W"});
            }
            if !(75..=87).contains(&temp) {
                return json!({"ok": false, "error": "Temperatura alvo deve ficar entre 75 e 87 °C"});
            }

            if let Some(t) = cpu_t_override { cpu_curve["temps"] = json!(t); }
            if let Some(p) = cpu_p_override { cpu_curve["pcts"] = json!(p); }
            if let Some(e) = cpu_en_override { cpu_curve["enabled"] = Value::Bool(e); }
            if let Some(t) = gpu_t_override { gpu_curve["temps"] = json!(t); }
            if let Some(p) = gpu_p_override { gpu_curve["pcts"] = json!(p); }
            if let Some(e) = gpu_en_override { gpu_curve["enabled"] = Value::Bool(e); }
            let cpu_temps: Vec<i64> = cpu_curve["temps"].as_array().map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
            let cpu_pcts: Vec<i64> = cpu_curve["pcts"].as_array().map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
            let gpu_temps: Vec<i64> = gpu_curve["temps"].as_array().map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
            let gpu_pcts: Vec<i64> = gpu_curve["pcts"].as_array().map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
            let cpu_en = cpu_curve["enabled"].as_bool().unwrap_or(false);
            let gpu_en = gpu_curve["enabled"].as_bool().unwrap_or(false);
            if let Err(e) = manual_validate_curve("CPU", &cpu_temps, &cpu_pcts) {
                return json!({"ok": false, "error": e});
            }
            if let Err(e) = manual_validate_curve("GPU", &gpu_temps, &gpu_pcts) {
                return json!({"ok": false, "error": e});
            }
            cpu_curve["enabled"] = Value::Bool(cpu_en);
            gpu_curve["enabled"] = Value::Bool(gpu_en);

            let values = json!({"pl1": pl1, "pl2": pl2, "boost": boost, "temp": temp});
            let curves = json!({
                "cpu": {"enabled": cpu_en, "temps": cpu_temps, "pcts": cpu_pcts},
                "gpu": {"enabled": gpu_en, "temps": gpu_temps, "pcts": gpu_pcts},
            });
            let previous = if existing.get("previous").and_then(|p| p.get("attrs")).map(|a| a.is_object()).unwrap_or(false) {
                let mut p = existing["previous"].clone();
                if p.get("curves").map(|c| c.is_object()).unwrap_or(false) == false {
                    p["curves"] = raw_cur["curves"].clone();
                }
                p
            } else {
                json!({"attrs": current_attrs, "curves": raw_cur["curves"].clone()})
            };

            // O asusd exige tuning habilitado para aceitar asusctl armoury set.
            // Habilitamos temporariamente para gravar os atributos, aplicamos as
            // curvas e só então pausamos o tuning automático para o asusd não
            // sobrescrever o modo manual em trocas de fonte/perfil.
            let tuning_on_for_apply = manual_tuning_set(true);
            thread::sleep(Duration::from_millis(120));
            let mut results = Vec::new();
            let mut all_ok = true;
            for (attr, val) in [("ppt_pl1_spl", pl1), ("ppt_pl2_sppt", pl2), ("nv_dynamic_boost", boost), ("nv_temp_target", temp)] {
                let (rc, out, err) = cmd_output("asusctl", &["armoury", "set", attr, &val.to_string()]);
                let ok = asusctl_success(rc, &out, &err);
                if !ok { all_ok = false; }
                results.push(json!({"kind": "attr", "attr": attr, "value": val, "ok": ok, "stdout": out.trim(), "stderr": err.trim()}));
            }
            let cpu_res = manual_apply_curve_pct(&profile, "cpu", &cpu_temps, &cpu_pcts, cpu_en);
            if cpu_res["ok"] != true { all_ok = false; }
            results.push(json!({"kind": "curve", "result": cpu_res}));
            let gpu_res = manual_apply_curve_pct(&profile, "gpu", &gpu_temps, &gpu_pcts, gpu_en);
            if gpu_res["ok"] != true { all_ok = false; }
            results.push(json!({"kind": "curve", "result": gpu_res}));

            if !all_ok {
                let tuning_on = manual_tuning_set(true);
                let (rollback_attrs, rollback_curves) = manual_restore_previous(&profile, &previous);
                if existing_active {
                    let _ = manual_tuning_set(false);
                }
                return json!({
                    "ok": false,
                    "profile": profile,
                    "error": "falha ao aplicar o modo manual; valores e curvas anteriores restaurados",
                    "results": results,
                    "rollback": {"attrs": rollback_attrs, "curves": rollback_curves, "tuning": tuning_on},
                    "previous": previous,
                });
            }
            let tuning_off = manual_tuning_set(false);
            thread::sleep(Duration::from_millis(250));
            let attrs_after: Value = manual_current_attrs();
            let attrs_match = attrs_after.get("pl1").and_then(|v| v.as_i64()) == Some(pl1)
                && attrs_after.get("pl2").and_then(|v| v.as_i64()) == Some(pl2)
                && attrs_after.get("boost").and_then(|v| v.as_i64()) == Some(boost)
                && attrs_after.get("temp").and_then(|v| v.as_i64()) == Some(temp);
            if !attrs_match {
                let tuning_on = manual_tuning_set(true);
                let (rollback_attrs, rollback_curves) = manual_restore_previous(&profile, &previous);
                if existing_active {
                    let _ = manual_tuning_set(false);
                }
                return json!({
                    "ok": false,
                    "profile": profile,
                    "error": "os ajustes de energia não permaneceram após aplicar (o asusd pode ter reaplicado o perfil); valores anteriores restaurados",
                    "attrs_after": attrs_after,
                    "results": results,
                    "rollback": {"attrs": rollback_attrs, "curves": rollback_curves, "tuning": tuning_on},
                    "previous": previous,
                });
            }
            let readback = fan_curves_for_profile(&profile);
            if let Some(profs) = state["profiles"].as_object_mut() {
                profs.insert(profile.clone(), json!({
                    "active": true,
                    "values": values,
                    "curves": curves,
                    "previous": previous,
                    "updated_epoch": now_epoch(),
                }));
            }
            state["version"] = json!(2);
            if let Some(dir) = path.parent() {
                let _ = fs::create_dir_all(dir);
            }
            if let Err(e) = write_atomic(&path, &(serde_json::to_string_pretty(&state).unwrap_or_default() + "\n"), 0o644) {
                let tuning_on = manual_tuning_set(true);
                let (rollback_attrs, rollback_curves) = manual_restore_previous(&profile, &previous);
                if existing_active {
                    let _ = manual_tuning_set(false);
                }
                return json!({
                    "ok": false,
                    "error": format!("falha ao salvar estado: {e}"),
                    "rollback": {"attrs": rollback_attrs, "curves": rollback_curves, "tuning": tuning_on},
                });
            }
            json!({
                "ok": true,
                "active": true,
                "profile": profile,
                "values": values,
                "curves": curves,
                "previous": previous,
                "results": results,
                "tuning_on_for_apply": tuning_on_for_apply,
                "tuning_off": tuning_off,
                "attrs_after": attrs_after,
                "attrs_match": attrs_match,
                "readback": readback,
                "state": state,
            })
        }
        "reset" => {
            if let Err(e) = need_root("manual reset") {
                return e;
            }
            let profile = canonical_profile();
            let mut state = manual_state_load_v2(&path);
            let active = state["profiles"].get(&profile).and_then(|p| p.get("active")).and_then(|v| v.as_bool()).unwrap_or(false);
            if !active {
                return json!({"ok": true, "active": false, "profile": profile, "skipped": "nenhum modo manual ativo neste modo"});
            }
            let previous = state["profiles"][&profile]["previous"].clone();
            let tuning_on = manual_tuning_set(true);
            thread::sleep(Duration::from_millis(150));
            let (restored_attrs, restored_curves) = manual_restore_previous(&profile, &previous);
            let attrs_ok = restored_attrs.iter().all(|r| r["ok"] == true);
            let curves_ok = restored_curves.iter().all(|r| r["ok"] == true);
            if attrs_ok && curves_ok {
                if let Some(profs) = state["profiles"].as_object_mut() {
                    profs.remove(&profile);
                }
                state["version"] = json!(2);
                let _ = write_atomic(&path, &(serde_json::to_string_pretty(&state).unwrap_or_default() + "\n"), 0o644);
            }
            json!({
                "ok": attrs_ok && curves_ok,
                "active": !(attrs_ok && curves_ok),
                "profile": profile,
                "restored": {"attrs": restored_attrs, "curves": restored_curves, "tuning": tuning_on},
                "state": state,
            })
        }
        other => json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "manual status|apply ...|reset"}),
    }
}

fn modern_standby_cmd(rest: &[&str]) -> Value {
    let sleep_path = PathBuf::from("/etc/systemd/sleep.conf.d/10-asustuf-modern-standby.conf");
    let logind_path = PathBuf::from("/etc/systemd/logind.conf.d/10-asustuf-modern-standby.conf");
    let marker = "# managed by asustuf-helper modern-standby";
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => modern_standby_state(),
        "enable" => {
            if let Err(e) = need_root("modern-standby enable") {
                return e;
            }
            let mut delay: u64 = 60;
            let mut i = 1;
            while i < rest.len() {
                if rest[i] == "--delay-min" && i + 1 < rest.len() {
                    delay = rest[i + 1].parse::<u64>().unwrap_or(0);
                    i += 2;
                } else {
                    i += 1;
                }
            }
            if !(5..=720).contains(&delay) {
                return json!({"ok": false, "error": "atraso inválido: use --delay-min entre 5 e 720 minutos"});
            }
            let pre = modern_standby_preflight();
            if pre["ok"] != true {
                return json!({"ok": false, "error": "pré-requisitos de hibernação não atendidos", "preflight": pre});
            }
            if let Some(dir) = sleep_path.parent() {
                if let Err(e) = fs::create_dir_all(dir) {
                    return json!({"ok": false, "error": format!("falha ao criar {}: {e}", dir.display())});
                }
            }
            if let Some(dir) = logind_path.parent() {
                if let Err(e) = fs::create_dir_all(dir) {
                    return json!({"ok": false, "error": format!("falha ao criar {}: {e}", dir.display())});
                }
            }
            // Nunca sobrescreve arquivo de terceiros; e guarda backup dos
            // arquivos gerenciados antes de regravá-los.
            for p in [&sleep_path, &logind_path] {
                if p.is_file() {
                    let txt = fs::read_to_string(p).unwrap_or_default();
                    if !txt.contains(marker) {
                        return json!({
                            "ok": false,
                            "error": format!("{} existe e não foi criado pelo asustuf-helper; recusando sobrescrever", p.display()),
                        });
                    }
                }
            }
            let backup_dir = PathBuf::from("/var/lib/asustuf/backups/modern-standby");
            let mut backups: Vec<String> = Vec::new();
            let stamp = now_epoch();
            for (p, name) in [
                (&sleep_path, "sleep.conf.d-10-asustuf-modern-standby.conf"),
                (&logind_path, "logind.conf.d-10-asustuf-modern-standby.conf"),
            ] {
                if p.is_file() {
                    if let Err(e) = fs::create_dir_all(&backup_dir) {
                        return json!({"ok": false, "error": format!("falha ao criar {}: {e}", backup_dir.display())});
                    }
                    let bak = backup_dir.join(format!("{name}.{stamp}.bak"));
                    if let Err(e) = fs::copy(p, &bak) {
                        return json!({"ok": false, "error": format!("falha ao fazer backup de {}: {e}", p.display())});
                    }
                    let _ = fs::set_permissions(&bak, fs::Permissions::from_mode(0o600));
                    backups.push(bak.to_string_lossy().to_string());
                }
            }
            let sleep_text = format!("{marker}\n[Sleep]\nAllowSuspendThenHibernate=yes\nHibernateDelaySec={delay}min\n");
            let logind_text = format!("{marker}\n[Login]\nHandleLidSwitch=suspend-then-hibernate\nHandleLidSwitchDocked=ignore\nHandleSuspendKey=suspend-then-hibernate\n");
            if let Err(e) = fs::write(&sleep_path, sleep_text) {
                return json!({"ok": false, "error": format!("falha ao gravar {}: {e}", sleep_path.display())});
            }
            let _ = fs::set_permissions(&sleep_path, fs::Permissions::from_mode(0o644));
            if let Err(e) = fs::write(&logind_path, logind_text) {
                let _ = fs::remove_file(&sleep_path);
                return json!({"ok": false, "error": format!("falha ao gravar {}: {e}", logind_path.display())});
            }
            let _ = fs::set_permissions(&logind_path, fs::Permissions::from_mode(0o644));
            let (rrc, rout, rerr) = cmd_output("systemctl", &["reload", "systemd-logind.service"]);
            json!({
                "ok": true,
                "enabled": true,
                "delay_min": delay,
                "sleep_conf": sleep_path.to_string_lossy(),
                "logind_conf": logind_path.to_string_lossy(),
                "backups": backups,
                "logind_reload": {"ok": rrc == 0, "rc": rrc, "stdout": rout.trim(), "stderr": rerr.trim()},
                "note": "Suspensão assistida ativada: ao suspender via logind/tampa, o sistema hiberna após o atraso configurado. O PowerDevil pode precisar usar suspender-e-hibernar; desative para voltar ao comportamento anterior.",
                "preflight": pre,
            })
        }
        "disable" => {
            if let Err(e) = need_root("modern-standby disable") {
                return e;
            }
            let mut removed = Vec::new();
            for p in [&sleep_path, &logind_path] {
                if p.is_file() {
                    let txt = fs::read_to_string(p).unwrap_or_default();
                    if txt.contains(marker) {
                        if fs::remove_file(p).is_ok() {
                            removed.push(p.to_string_lossy().to_string());
                        }
                    }
                }
            }
            let (rrc, _, _) = cmd_output("systemctl", &["reload", "systemd-logind.service"]);
            json!({"ok": true, "enabled": false, "removed": removed, "logind_reload_rc": rrc})
        }
        other => json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "modern-standby status|enable [--delay-min N]|disable"}),
    }
}

fn eco_refresh_cmd(rest: &[&str]) -> Value {
    let path = PathBuf::from("/var/lib/asustuf/settings.json");
    let mut cur = fs::read_to_string(&path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or_else(|| json!({}));
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => {
            return json!({
                "ok": true,
                "enabled": cur.get("eco_refresh").and_then(|v| v.as_bool()).unwrap_or(false),
                "path": path.to_string_lossy(),
            });
        }
        "enable" | "on" | "disable" | "off" => {
            if let Err(e) = need_root("eco-refresh") {
                return e;
            }
            let enabled = sub == "enable" || sub == "on";
            if let Some(obj) = cur.as_object_mut() {
                obj.insert("eco_refresh".into(), Value::Bool(enabled));
            } else {
                cur = json!({"eco_refresh": enabled});
            }
            if let Some(dir) = path.parent() {
                if let Err(e) = fs::create_dir_all(dir) {
                    return json!({"ok": false, "error": format!("falha ao criar {}: {e}", dir.display())});
                }
            }
            let tmp = path.with_file_name(format!("settings.json.tmp-{}", std::process::id()));
            let text = serde_json::to_string_pretty(&cur).unwrap_or_else(|_| "{}".into()) + "\n";
            if let Err(e) = fs::write(&tmp, text) {
                return json!({"ok": false, "error": format!("falha ao gravar {}: {e}", tmp.display())});
            }
            let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(0o644));
            if let Err(e) = fs::rename(&tmp, &path) {
                let _ = fs::remove_file(&tmp);
                return json!({"ok": false, "error": format!("falha ao renomear {}: {e}", path.display())});
            }
            return json!({
                "ok": true,
                "enabled": enabled,
                "path": path.to_string_lossy(),
                "note": "Aplique em ApplyEcoRefresh (daemon) para mudar a taxa agora.",
            });
        }
        other => json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "eco-refresh status|enable|disable"}),
    }
}

fn cpu_cores_cmd(root: &Path, rest: &[&str]) -> Value {
    let tool = root.join("bin/asustuf-cpu-cores");
    if !tool.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", tool.display())});
    }
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => {}
        "set" => {
            if let Err(e) = need_root("cpu-cores set") {
                return e;
            }
        }
        other => return json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "cpu-cores status|set --p N --e M"}),
    }
    let (rc, out, err) = cmd_output(tool.to_str().unwrap_or(""), rest);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                if !err.trim().is_empty() {
                    v["stderr"] = Value::String(err.trim().to_string());
                }
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out.trim(), "stderr": err.trim()}),
    }
}

fn keyboard_rgb_cmd(root: &Path, rest: &[&str]) -> Value {
    let tool = root.join("bin/asustuf-keyboard-rgb");
    if !tool.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", tool.display())});
    }
    let sub = rest.first().copied().unwrap_or("status");
    match sub {
        "status" => {}
        "set" | "apply-saved" | "brightness" => {
            if let Err(e) = need_root("keyboard-rgb") {
                return e;
            }
        }
        other => return json!({"ok": false, "error": format!("subcomando inválido: {other}"), "usage": "keyboard-rgb status|set ...|apply-saved|brightness <0..3>"}),
    }
    let (rc, out, err) = cmd_output(tool.to_str().unwrap_or(""), rest);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                if !err.trim().is_empty() {
                    v["stderr"] = Value::String(err.trim().to_string());
                }
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out.trim(), "stderr": err.trim()}),
    }
}

fn cardwire_start() -> Value {
    let before = systemd_active("cardwired");
    if before != "active" {
        let (rc, out, err) = cmd_output("systemctl", &["start", "cardwired"]);
        if rc != 0 {
            return json!({"ok": false, "error": format!("systemctl start cardwired rc={rc}: {} {}", out.trim(), err.trim())});
        }
    }
    // Espera o D-Bus do daemon ficar pronto.
    let mut alive = false;
    let mut last = String::new();
    for _ in 0..20 {
        thread::sleep(Duration::from_millis(300));
        let (rc, out, err) = cmd_output("cardwire", &["manager", "status"]);
        if rc == 0 && out.contains("Daemon is alive") {
            alive = true;
            break;
        }
        last = format!("rc={rc} {}{}", out.trim(), err.trim());
    }
    json!({
        "ok": alive,
        "service_before": before,
        "service_after": systemd_active("cardwired"),
        "error": if alive { Value::Null } else { Value::String(format!("cardwired nao respondeu: {last}")) },
        "state": cardwire_state(),
    })
}

fn cardwire_set(mode: &str) -> Value {
    if mode != "integrated" && mode != "hybrid" {
        return json!({"ok": false, "error": format!("modo cardwire invalido: {mode}")});
    }
    // Trava de seguranca: nunca bloquear a dGPU enquanto ela conduz o painel (MUX dGPU).
    if mode == "integrated" && panel_mux_state() == "dgpu" {
        return json!({
            "ok": false,
            "error": "RECUSA: painel esta no MUX dGPU; volte o MUX para igpu antes de bloquear a dGPU",
            "panel_mux": panel_mux_state(),
        });
    }
    // Early-return: se o cardwired já está ativo no modo pedido, com o bloqueio
    // correspondente e config segura, não reaplica `cardwire set` nem dorme
    // 800 ms (evita reaplicação redundante na política/UI).
    let cur = cardwire_state();
    let mode_ok = cur["available"] == true
        && cur["service"].as_str() == Some("active")
        && cur["mode"].as_str().map(|m| m.eq_ignore_ascii_case(mode)).unwrap_or(false);
    let nv_block_ok = mode != "integrated"
        || cur["nvidia_block_config"].as_str()
            .map(|s| s.to_ascii_lowercase().ends_with("true")).unwrap_or(false);
    let dgpu_blocked = cur["gpus"].as_object().map(|o| {
        o.values().any(|g| {
            (g["device_type"] == "Discrete" || g["discrete"] == true)
                && g["blocked"].as_bool() == Some(true)
        })
    }).unwrap_or(false);
    let block_ok = if mode == "integrated" { dgpu_blocked } else { !dgpu_blocked };
    if mode_ok && nv_block_ok && block_ok {
        let lsof = cardwire_lsof_dgpu(&cur);
        return json!({
            "ok": true,
            "rc": 0,
            "requested": mode,
            "skipped": "already_in_mode",
            "panel_mux": panel_mux_state(),
            "state": cur,
            "dgpu_lsof": lsof,
        });
    }
    let start = cardwire_start();
    if start["ok"] != true {
        return json!({"ok": false, "stage": "start", "start": start});
    }
    let (rc, out, err) = cmd_output("cardwire", &["set", mode]);
    thread::sleep(Duration::from_millis(800));
    let state = cardwire_state();
    let lsof = cardwire_lsof_dgpu(&state);
    json!({
        "ok": rc == 0 && state["available"] == true && state["mode"].as_str().map(|m| m.eq_ignore_ascii_case(mode)).unwrap_or(false),
        "rc": rc,
        "requested": mode,
        "stdout": out.trim(),
        "stderr": err.trim(),
        "panel_mux": panel_mux_state(),
        "state": state,
        "dgpu_lsof": lsof,
    })
}

fn cardwire_lsof_dgpu(state: &Value) -> Value {
    let gpus = &state["gpus"];
    let mut dgpu_id: Option<u64> = None;
    if let Some(obj) = gpus.as_object() {
        for (k, g) in obj {
            let is_disc = g["device_type"] == "Discrete" || g["discrete"] == true || g["default"] == false && g["vendor"] == "nvidia";
            if is_disc {
                if let Some(id) = g["id"].as_u64().or_else(|| k.parse::<u64>().ok()) {
                    dgpu_id = Some(id);
                    break;
                }
            }
        }
    }
    let Some(id) = dgpu_id else {
        return json!({"error": "dGPU nao identificada no cardwire list"});
    };
    let (rc, out, err) = cmd_output("cardwire", &["gpu", &id.to_string(), "--lsof"]);
    json!({"id": id, "rc": rc, "stdout": out.trim(), "stderr": err.trim()})
}

fn cardwire_stop() -> Value {
    let hybrid = cardwire_set("hybrid");
    let (rc, out, err) = cmd_output("systemctl", &["stop", "cardwired"]);
    json!({
        "ok": rc == 0,
        "rc": rc,
        "stdout": out.trim(),
        "stderr": err.trim(),
        "service_after": systemd_active("cardwired"),
        "hybrid_step": hybrid,
    })
}

fn parse_bool_output(s: &str) -> Option<bool> {
    let low = s.trim().to_ascii_lowercase();
    if low.ends_with("true") {
        Some(true)
    } else if low.ends_with("false") {
        Some(false)
    } else {
        None
    }
}

fn append_eco_log(path: &str, msg: &str) -> String {
    let line = format!("[{}] {msg}", now_epoch());
    if let Some(parent) = Path::new(path).parent() {
        let _ = fs::create_dir_all(parent);
    }
    if let Ok(mut f) = OpenOptions::new().create(true).append(true).open(path) {
        let _ = writeln!(f, "{line}");
    }
    line
}

fn write_atomic(path: &Path, content: &str, mode: u32) -> Result<(), String> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| format!("mkdir {}: {e}", parent.display()))?;
    }
    let name = path
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("arquivo");
    let tmp = path.with_file_name(format!(".{name}.tmp-{}", std::process::id()));
    fs::write(&tmp, content).map_err(|e| format!("escrever {}: {e}", tmp.display()))?;
    let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(mode));
    fs::rename(&tmp, path).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("renomear {} -> {}: {e}", tmp.display(), path.display())
    })
}

fn load_json(path: &Path) -> Option<Value> {
    fs::read_to_string(path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
}

fn state_dm_unit(state: Option<&Value>) -> String {
    state
        .and_then(|s| s.get("dm_unit"))
        .and_then(|v| v.as_str())
        .filter(|u| valid_unit_name(u))
        .map(|u| u.to_string())
        .unwrap_or_else(display_manager_unit)
}

fn eco_dropin_paths(dm_unit: &str) -> (PathBuf, PathBuf) {
    (
        PathBuf::from("/etc/systemd/system/cardwired.service.d").join(ECO_DROPIN_NAME),
        PathBuf::from("/etc/systemd/system")
            .join(format!("{dm_unit}.d"))
            .join(ECO_DROPIN_NAME),
    )
}

fn capture_dropin(path: &Path) -> Value {
    let meta = fs::metadata(path).ok();
    let dir_existed = path.parent().map(|p| p.exists()).unwrap_or(false);
    let content = if meta.is_some() {
        fs::read_to_string(path).ok()
    } else {
        None
    };
    let managed = content
        .as_deref()
        .map(|c| c.contains(ECO_MARKER))
        .unwrap_or(false);
    // Drop-in já gerado por nós sem estado (enable parcial): não é "anterior".
    let existed = meta.is_some() && !managed;
    let mode = meta.as_ref().map(|m| m.permissions().mode() & 0o777);
    json!({
        "path": path.to_string_lossy(),
        "existed": existed,
        "dir_existed": dir_existed,
        "content": if existed { content } else { None },
        "mode": if existed { mode } else { None },
    })
}

fn restore_dropin_entry(entry: &Value, warnings: &mut Vec<String>) -> bool {
    let path_s = entry.get("path").and_then(|v| v.as_str()).unwrap_or("");
    if path_s.is_empty() {
        warnings.push("drop-in sem caminho no estado".to_string());
        return false;
    }
    let path = Path::new(path_s);
    if !path.starts_with("/etc/systemd/system")
        || path
            .components()
            .any(|c| matches!(c, std::path::Component::ParentDir))
    {
        warnings.push(format!("caminho de drop-in fora de /etc/systemd/system ignorado: {path_s}"));
        return false;
    }
    let exists_now = path.exists();
    if exists_now {
        match fs::read_to_string(path) {
            Ok(cur) => {
                if !cur.contains(ECO_MARKER) {
                    warnings.push(format!(
                        "drop-in {path_s} não é gerenciado pelo eco enable (ex.: teste armado); mantido sem alteração"
                    ));
                    return true;
                }
            }
            Err(e) => {
                warnings.push(format!("não foi possível ler drop-in {path_s}: {e}; mantido"));
                return false;
            }
        }
    }
    let prev_existed = entry.get("existed").and_then(|v| v.as_bool()).unwrap_or(false);
    if prev_existed {
        let content = entry.get("content").and_then(|v| v.as_str()).unwrap_or("");
        let mode = entry.get("mode").and_then(|v| v.as_u64()).unwrap_or(0o644) as u32;
        if let Err(e) = write_atomic(path, content, mode) {
            warnings.push(format!("falha ao restaurar drop-in {path_s}: {e}"));
            return false;
        }
    } else if exists_now {
        if let Err(e) = fs::remove_file(path) {
            warnings.push(format!("falha ao remover drop-in {path_s}: {e}"));
            return false;
        }
        if entry.get("dir_existed").and_then(|v| v.as_bool()) == Some(false) {
            if let Some(parent) = path.parent() {
                let _ = fs::remove_dir(parent);
            }
        }
    }
    true
}

fn capture_cardwire_previous() -> Value {
    let cfg_nv = cardwire_config_value("experimental-nvidia-block")
        .ok()
        .and_then(|v| parse_bool_output(&v).map(|b| b.to_string()));
    let cfg_bat = cardwire_config_value("battery-auto-switch")
        .ok()
        .and_then(|v| parse_bool_output(&v).map(|b| b.to_string()));
    let live_mode = cardwire_get_mode();
    let mode_path = Path::new(CARDWIRE_MODE_JSON);
    let meta = fs::metadata(mode_path).ok();
    let content = fs::read_to_string(mode_path).ok();
    let mode_json_mode = content.as_deref().and_then(parse_mode_json);
    let mode = live_mode.or(mode_json_mode);
    json!({
        "experimental_nvidia_block": cfg_nv,
        "battery_auto_switch": cfg_bat,
        "mode": mode,
        "mode_json_existed": meta.is_some(),
        "mode_json_content": content,
        "mode_json_mode": meta.as_ref().map(|m| m.permissions().mode() & 0o777),
    })
}

fn capture_file_entry(path: &Path) -> Value {
    let meta = fs::metadata(path).ok();
    let content = if meta.is_some() {
        fs::read_to_string(path).ok()
    } else {
        None
    };
    json!({
        "path": path.to_string_lossy(),
        "existed": meta.is_some(),
        "content": content,
        "mode": meta.as_ref().map(|m| m.permissions().mode() & 0o777),
    })
}

fn restore_file_entry(entry: &Value, allowed: &[&str], warnings: &mut Vec<String>) -> (bool, bool) {
    let path_s = entry.get("path").and_then(|v| v.as_str()).unwrap_or("");
    if path_s.is_empty() || !allowed.contains(&path_s) {
        warnings.push(format!("arquivo fora da lista permitida ignorado: {path_s:?}"));
        return (false, false);
    }
    let path = Path::new(path_s);
    let existed = entry.get("existed").and_then(|v| v.as_bool()).unwrap_or(false);
    let cur = fs::read_to_string(path).ok();
    if existed {
        let content = entry.get("content").and_then(|v| v.as_str()).unwrap_or("");
        if cur.as_deref() == Some(content) {
            return (true, false);
        }
        let mode = entry.get("mode").and_then(|v| v.as_u64()).unwrap_or(0o644) as u32;
        match write_atomic(path, content, mode) {
            Ok(()) => (true, true),
            Err(e) => {
                warnings.push(format!("falha ao restaurar {path_s}: {e}"));
                (false, false)
            }
        }
    } else if path.exists() {
        match fs::remove_file(path) {
            Ok(()) => (true, true),
            Err(e) => {
                warnings.push(format!("falha ao remover {path_s}: {e}"));
                (false, false)
            }
        }
    } else {
        (true, false)
    }
}

fn apply_asusd_eco_patch() -> Result<Value, String> {
    let path = Path::new(ASUSD_RON_PATH);
    if !path.is_file() {
        return Ok(json!({"ok": true, "skipped": "asusd.ron ausente", "path": ASUSD_RON_PATH}));
    }
    let text = fs::read_to_string(path).map_err(|e| format!("ler {ASUSD_RON_PATH}: {e}"))?;
    let (patched, info) = patch_asusd_ron_eco(&text);
    if !info["errors"].as_array().map(|a| a.is_empty()).unwrap_or(false) {
        return Err(format!("asusd.ron: {}", info["errors"]));
    }
    let changed = info["changed"] == true;
    if changed {
        write_atomic(path, &patched, 0o644)?;
        thread::sleep(Duration::from_millis(350));
    }
    Ok(json!({"ok": true, "path": ASUSD_RON_PATH, "changed": changed, "patch": info}))
}

fn restore_asusd_eco_previous(entry: &Value, warnings: &mut Vec<String>) -> (bool, bool) {
    let (ok, changed) = restore_file_entry(entry, &[ASUSD_RON_PATH], warnings);
    if ok && changed && systemd_active("asusd") == "active" {
        let (rc, out, err) = cmd_output("systemctl", &["restart", "asusd.service"]);
        thread::sleep(Duration::from_millis(600));
        if rc != 0 {
            warnings.push(format!(
                "asusd não reiniciou após restaurar asusd.ron: rc={rc} {} {}",
                out.trim(),
                err.trim()
            ));
        }
    }
    (ok, changed)
}

fn sysfs_write_str(path: &str, value: &str) -> Result<(), String> {
    let mut f = OpenOptions::new()
        .write(true)
        .open(path)
        .map_err(|e| format!("abrir {path}: {e}"))?;
    f.write_all(format!("{value}\n").as_bytes())
        .map_err(|e| format!("escrever {path}: {e}"))
}

fn set_epp_all(epp: &str) -> Value {
    let mut written = 0usize;
    let mut errors: Vec<String> = Vec::new();
    let rd = match fs::read_dir("/sys/devices/system/cpu") {
        Ok(r) => r,
        Err(e) => return json!({"ok": false, "value": epp, "written": 0, "error": e.to_string()}),
    };
    for e in rd.flatten() {
        let name = e.file_name().to_string_lossy().to_string();
        if !name.starts_with("cpu") || !name[3..].chars().all(|c| c.is_ascii_digit()) {
            continue;
        }
        let p = e.path().join("cpufreq/energy_performance_preference");
        if !p.is_file() {
            continue;
        }
        match sysfs_write_str(p.to_str().unwrap_or(""), epp) {
            Ok(()) => written += 1,
            Err(err) => errors.push(format!("{}: {err}", p.display())),
        }
    }
    json!({"ok": errors.is_empty() && written > 0, "value": epp, "written": written, "errors": errors})
}

fn eco_apply_boot_profile() -> Value {
    if let Err(e) = need_root("eco apply-boot-profile") {
        return e;
    }
    let state = load_json(Path::new(ECO_STATE_FILE));
    let enabled = state
        .as_ref()
        .and_then(|s| s.get("enabled"))
        .and_then(|v| v.as_bool())
        .unwrap_or(false);
    if !enabled {
        return json!({"ok": true, "skipped": "eco_disabled"});
    }
    let ac = ac_online();
    let target = if ac { "performance" } else { "quiet" };
    let epp = if ac { "balance_performance" } else { "power" };
    let cur = read_trim("/sys/firmware/acpi/platform_profile").unwrap_or_default();
    let mut action = "skipped_already_current";
    if !cur.eq_ignore_ascii_case(target) {
        if let Err(e) = sysfs_write_str("/sys/firmware/acpi/platform_profile", target) {
            return json!({"ok": false, "stage": "platform_profile", "error": e, "target": target});
        }
        action = "written";
    }
    let after = read_trim("/sys/firmware/acpi/platform_profile").unwrap_or_default();
    let epp_res = set_epp_all(epp);
    let logged = append_eco_log(
        ECO_LOG_FILE,
        &format!(
            "eco apply-boot-profile ac={ac} cur={cur:?} target={target} action={action} after={after:?} epp={epp} epp_written={}",
            epp_res["written"]
        ),
    );
    json!({
        "ok": after.eq_ignore_ascii_case(target),
        "ac_online": ac,
        "target": target,
        "action": action,
        "before": cur,
        "after": after,
        "epp": epp_res,
        "log": logged,
        "note": "Perfil aplicado no início do boot (dGPU ainda em D0), antes do cardwired/display manager; evita write de platform_profile em D3cold.",
    })
}

fn dgpu_power_state() -> Option<String> {
    if let Ok(v) = serde_json::from_str::<Value>(&cmd_output("cardwire", &["list", "--json"]).1) {
        if let Some(obj) = v.as_object() {
            for g in obj.values() {
                let is_dgpu = g.get("discrete").and_then(|b| b.as_bool()) == Some(true)
                    || g.get("pci").and_then(|s| s.as_str()).map(|s| s.contains("01:00.0")).unwrap_or(false)
                    || g.get("vendor").and_then(|s| s.as_str()).map(|s| s.to_ascii_lowercase().contains("nvidia")).unwrap_or(false);
                if is_dgpu {
                    let id = g.get("id").map(|x| x.to_string().trim_matches('"').to_string()).unwrap_or_default();
                    if !id.is_empty() {
                        let (rc, out, _) = cmd_output("cardwire", &["gpu", &id, "--power"]);
                        if rc == 0 {
                            if let Some(last) = out.lines().rev().find(|l| !l.trim().is_empty()) {
                                return Some(last.trim().to_string());
                            }
                        }
                    }
                }
            }
        }
    }
    // fallback somente leitura (funciona quando o daemon do cardwire está parado)
    read_trim("/sys/bus/pci/devices/0000:01:00.0/power_state")
}

fn cardwire_config_set(key: &str, val: &str) -> Result<String, String> {
    let (rc, out, err) = cmd_output("cardwire", &["config", key, val]);
    if rc == 0 {
        Ok(out.trim().to_string())
    } else {
        Err(format!(
            "cardwire config {key} {val} rc={rc}: {}{}",
            out.trim(),
            err.trim()
        ))
    }
}

/// Restaura configs e modo persistido do cardwire a partir do snapshot `previous`.
fn restore_cardwire_previous(previous: &Value, ensure_daemon: bool) -> Value {
    let mut steps: Vec<Value> = Vec::new();
    let mut warnings: Vec<String> = Vec::new();
    let mut ok = true;
    let prev_cw = previous.get("cardwire").cloned().unwrap_or(Value::Null);
    let need_cli = prev_cw
        .get("experimental_nvidia_block")
        .and_then(|v| v.as_str())
        .is_some()
        || prev_cw
            .get("battery_auto_switch")
            .and_then(|v| v.as_str())
            .is_some()
        || prev_cw.get("mode").and_then(|v| v.as_str()).is_some();
    let daemon_ok = if ensure_daemon {
        let start = cardwire_start();
        let ok = start["ok"] == true;
        steps.push(json!({"action": "cardwire_start", "ok": ok, "service_after": start["service_after"]}));
        if !ok {
            warnings.push(format!("cardwired não iniciou para restaurar cardwire: {}", start["error"]));
        }
        ok
    } else {
        systemd_active("cardwired") == "active"
    };
    if daemon_ok {
        for (key, field) in [
            ("experimental-nvidia-block", "experimental_nvidia_block"),
            ("battery-auto-switch", "battery_auto_switch"),
        ] {
            if let Some(val) = prev_cw.get(field).and_then(|v| v.as_str()) {
                if val == "true" || val == "false" {
                    match cardwire_config_set(key, val) {
                        Ok(out) => steps.push(json!({"action": "cardwire_config", "key": key, "value": val, "ok": true, "stdout": out})),
                        Err(e) => {
                            ok = false;
                            warnings.push(e.clone());
                            steps.push(json!({"action": "cardwire_config", "key": key, "value": val, "ok": false, "error": e}));
                        }
                    }
                }
            }
        }
    } else if need_cli {
        ok = false;
        warnings.push("cardwired inativo: não foi possível restaurar configs via CLI".to_string());
    }
    let prev_mode = prev_cw
        .get("mode")
        .and_then(|v| v.as_str())
        .map(|s| s.to_ascii_lowercase());
    let prev_mode_valid = prev_mode
        .as_deref()
        .map(|m| matches!(m, "integrated" | "hybrid" | "smart"))
        .unwrap_or(false);
    if daemon_ok && prev_mode_valid {
        let m = prev_mode.unwrap_or_else(|| "hybrid".to_string());
        let (rc, out, err) = cmd_output("cardwire", &["set", &m]);
        if rc == 0 {
            steps.push(json!({"action": "cardwire_set", "mode": m, "ok": true, "stdout": out.trim()}));
        } else {
            ok = false;
            let msg = format!("cardwire set {m} rc={rc}: {}{}", out.trim(), err.trim());
            warnings.push(msg.clone());
            steps.push(json!({"action": "cardwire_set", "mode": m, "ok": false, "error": msg}));
        }
    } else if let Some(content) = prev_cw.get("mode_json_content").and_then(|v| v.as_str()) {
        let mode = prev_cw
            .get("mode_json_mode")
            .and_then(|v| v.as_u64())
            .unwrap_or(0o644) as u32;
        match write_atomic(Path::new(CARDWIRE_MODE_JSON), content, mode) {
            Ok(()) => steps.push(json!({"action": "mode_json_restore", "ok": true})),
            Err(e) => {
                ok = false;
                warnings.push(e.clone());
                steps.push(json!({"action": "mode_json_restore", "ok": false, "error": e}));
            }
        }
    } else if prev_cw.get("mode_json_existed").and_then(|v| v.as_bool()) == Some(false) {
        match fs::remove_file(CARDWIRE_MODE_JSON) {
            Ok(()) => steps.push(json!({"action": "mode_json_remove", "ok": true})),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                steps.push(json!({"action": "mode_json_remove", "ok": true, "already_absent": true}))
            }
            Err(e) => {
                warnings.push(format!("falha ao remover {CARDWIRE_MODE_JSON}: {e}"));
                steps.push(json!({"action": "mode_json_remove", "ok": false, "error": e.to_string()}));
            }
        }
    } else if daemon_ok {
        let (rc, out, err) = cmd_output("cardwire", &["set", "hybrid"]);
        if rc == 0 {
            steps.push(json!({"action": "cardwire_set", "mode": "hybrid", "ok": true, "fallback": true, "stdout": out.trim()}));
        } else {
            ok = false;
            let msg = format!("cardwire set hybrid rc={rc}: {}{}", out.trim(), err.trim());
            warnings.push(msg.clone());
            steps.push(json!({"action": "cardwire_set", "mode": "hybrid", "ok": false, "error": msg}));
        }
    }
    json!({"ok": ok, "daemon_ok": daemon_ok, "steps": steps, "warnings": warnings})
}

fn rollback_eco_extras(previous: &Value, warnings: &mut Vec<String>) -> (bool, Value) {
    let _ = cmd_output("systemctl", &["disable", ECO_PROFILE_UNIT]);
    let mut ok = true;
    let mut steps: Vec<Value> = Vec::new();
    if let Some(entry) = previous.get("eco_profile_unit").filter(|v| v.is_object()) {
        let (eok, changed) = restore_file_entry(entry, &[ECO_PROFILE_COMPAT_PATH], warnings);
        ok = ok && eok;
        steps.push(json!({"action": "restore_eco_profile_unit", "ok": eok, "changed": changed}));
    }
    if let Some(entry) = previous.get("asusd_ron").filter(|v| v.is_object()) {
        let (eok, changed) = restore_asusd_eco_previous(entry, warnings);
        ok = ok && eok;
        steps.push(json!({"action": "restore_asusd_ron", "ok": eok, "changed": changed}));
    }
    let _ = cmd_output("systemctl", &["daemon-reload"]);
    (ok, Value::Array(steps))
}

fn restore_eco_dropins_and_reload(previous: &Value, warnings: &mut Vec<String>) -> (bool, Value) {
    let mut ok = true;
    let mut steps: Vec<Value> = Vec::new();
    if let Some(arr) = previous.get("dropins").and_then(|v| v.as_array()) {
        for entry in arr {
            let ok_entry = restore_dropin_entry(entry, warnings);
            ok = ok && ok_entry;
            steps.push(json!({
                "action": "restore_dropin",
                "path": entry.get("path").cloned().unwrap_or(Value::Null),
                "ok": ok_entry,
            }));
        }
    } else {
        ok = false;
        warnings.push("previous.dropins ausente".to_string());
    }
    let (dr_rc, _, dr_err) = cmd_output("systemctl", &["daemon-reload"]);
    if dr_rc != 0 {
        ok = false;
        warnings.push(format!("systemctl daemon-reload rc={dr_rc}: {}", dr_err.trim()));
    }
    steps.push(json!({"action": "daemon_reload", "ok": dr_rc == 0}));
    (ok, Value::Array(steps))
}

fn restore_cardwired_enabled(prev_enabled: &str) -> (bool, Value) {
    let (rc, out, err) = if prev_enabled.starts_with("enabled") {
        cmd_output("systemctl", &["enable", "cardwired.service"])
    } else if prev_enabled == "masked" {
        cmd_output("systemctl", &["mask", "cardwired.service"])
    } else if prev_enabled.starts_with("static")
        || prev_enabled.starts_with("indirect")
        || prev_enabled.starts_with("generated")
    {
        (0, String::new(), String::new())
    } else {
        cmd_output("systemctl", &["disable", "cardwired.service"])
    };
    let after = systemd_unit_state("is-enabled", "cardwired.service");
    let ok = if prev_enabled.starts_with("enabled") {
        after.starts_with("enabled")
    } else if prev_enabled == "masked" {
        after == "masked"
    } else if prev_enabled.starts_with("static")
        || prev_enabled.starts_with("indirect")
        || prev_enabled.starts_with("generated")
    {
        true
    } else {
        !after.starts_with("enabled")
    };
    (
        ok && rc == 0,
        json!({
            "action": "restore_cardwired_enabled",
            "before": prev_enabled,
            "after": after,
            "ok": ok && rc == 0,
            "rc": rc,
            "stdout": out.trim(),
            "stderr": err.trim(),
        }),
    )
}

fn restore_cardwired_active(prev_active: &str) -> (bool, Value) {
    let (rc, out, err) = if prev_active == "active" {
        cmd_output("systemctl", &["start", "cardwired.service"])
    } else {
        cmd_output("systemctl", &["stop", "cardwired.service"])
    };
    let after = systemd_unit_state("is-active", "cardwired.service");
    let ok = if prev_active == "active" {
        after == "active"
    } else {
        after != "active"
    };
    (
        ok && rc == 0,
        json!({
            "action": "restore_cardwired_active",
            "before": prev_active,
            "after": after,
            "ok": ok && rc == 0,
            "rc": rc,
            "stdout": out.trim(),
            "stderr": err.trim(),
        }),
    )
}

fn eco_enable(root: &Path, dry: bool) -> Value {
    let dm_unit = display_manager_unit();
    let (cw_path, dm_path) = eco_dropin_paths(&dm_unit);
    let status_before = eco_status(root);
    let existing_state = load_json(Path::new(ECO_STATE_FILE));
    let cw_text = eco_dropin_cardwired(&dm_unit);
    let dm_text = eco_dropin_dm();
    let helper_exe = env::current_exe()
        .unwrap_or_else(|_| root.join("daemon/target/release/asustuf-helper"));
    let profile_unit_path = Path::new(ECO_PROFILE_COMPAT_PATH);
    let profile_unit_text = eco_profile_unit_text(root, &helper_exe);
    if dry {
        let already = existing_state.is_some() && status_before["fully_applied"] == true;
        let panel = panel_mux_state();
        let warnings = if panel == "dgpu" {
            json!(["painel está no MUX dGPU: eco enable real seria recusado; volte o MUX para iGPU antes"])
        } else {
            json!([])
        };
        let ron_preview = fs::read_to_string(ASUSD_RON_PATH)
            .ok()
            .map(|t| patch_asusd_ron_eco(&t).1)
            .unwrap_or_else(|| json!({"skipped": "asusd.ron ausente"}));
        return json!({
            "ok": true,
            "dry_run": true,
            "changed": false,
            "already_enabled": already,
            "dm_unit": dm_unit,
            "panel_mux": panel,
            "warnings": warnings,
            "dropins": {
                "cardwired": {"path": cw_path.to_string_lossy(), "content": cw_text},
                "display_manager": {"path": dm_path.to_string_lossy(), "content": dm_text},
            },
            "eco_profile_unit": {"path": profile_unit_path.to_string_lossy(), "content": profile_unit_text},
            "asusd_ron_patch_preview": ron_preview,
            "state_file": ECO_STATE_FILE,
            "planned_actions": [
                "iniciar cardwired e aplicar experimental-nvidia-block=true e battery-auto-switch=false",
                "cardwire set integrated (persistido em /var/lib/cardwire/mode.json)",
                format!("gravar drop-in {}", cw_path.display()),
                format!("gravar drop-in {}", dm_path.display()),
                format!("gravar unit {} (aplica Quiet na bateria/Performance no AC antes do cardwired/display manager)", profile_unit_path.display()),
                "patch opt-in em /etc/asusd/asusd.ron: desliga trocas automáticas de platform_profile em AC↔bateria e o tuning DC Quiet (nv_temp_target)",
                "systemctl daemon-reload && systemctl enable cardwired.service asustuf-eco-profile.service",
                "registrar estado anterior (incluindo asusd.ron e unit) e configuração aplicada em /etc/asustuf-eco-boot.json",
            ],
            "status": status_before,
        });
    }
    if let Err(e) = need_root("eco enable") {
        return e;
    }
    let panel = panel_mux_state();
    if panel == "dgpu" {
        return json!({
            "ok": false,
            "error": "RECUSA: painel está no MUX dGPU; volte o MUX para igpu antes de ativar o Eco no boot",
            "panel_mux": panel,
        });
    }
    if existing_state.is_some() && status_before["fully_applied"] == true {
        return json!({
            "ok": true,
            "changed": false,
            "already_enabled": true,
            "dm_unit": dm_unit,
            "status": status_before,
            "note": "Eco no boot já estava ativo e consistente; nada foi alterado",
        });
    }

    let enabled_before = systemd_unit_state("is-enabled", "cardwired.service");
    let active_before = systemd_unit_state("is-active", "cardwired.service");
    let start = cardwire_start();
    if start["ok"] != true {
        return json!({"ok": false, "stage": "cardwire_start", "start": start});
    }
    let mut previous = match existing_state.as_ref().and_then(|s| s.get("previous")) {
        Some(prev) if prev.is_object() => prev.clone(),
        _ => json!({
            "dropins": [capture_dropin(&cw_path), capture_dropin(&dm_path)],
            "cardwire": capture_cardwire_previous(),
            "cardwired_enabled": enabled_before.clone(),
            "cardwired_active": active_before.clone(),
        }),
    };
    if let Some(obj) = previous.as_object_mut() {
        if !obj.get("asusd_ron").map(|v| v.is_object()).unwrap_or(false) {
            obj.insert("asusd_ron".into(), capture_file_entry(Path::new(ASUSD_RON_PATH)));
        }
        if !obj.get("eco_profile_unit").map(|v| v.is_object()).unwrap_or(false) {
            obj.insert("eco_profile_unit".into(), capture_file_entry(profile_unit_path));
        }
    }
    let cleanup_daemon = active_before != "active";

    let mut apply_steps: Vec<Value> = Vec::new();
    let mut apply_err: Option<String> = None;
    let cfg_nv = cardwire_config_set("experimental-nvidia-block", "true");
    match &cfg_nv {
        Ok(o) => apply_steps.push(json!({"ok": true, "key": "experimental-nvidia-block", "stdout": o})),
        Err(e) => {
            apply_steps.push(json!({"ok": false, "key": "experimental-nvidia-block", "error": e}));
            apply_err = Some(e.clone());
        }
    }
    let cfg_bat = cardwire_config_set("battery-auto-switch", "false");
    match &cfg_bat {
        Ok(o) => apply_steps.push(json!({"ok": true, "key": "battery-auto-switch", "stdout": o})),
        Err(e) => {
            apply_steps.push(json!({"ok": false, "key": "battery-auto-switch", "error": e}));
            if apply_err.is_none() {
                apply_err = Some(e.clone());
            }
        }
    }
    if apply_err.is_none() {
        let (rc, out, err) = cmd_output("cardwire", &["set", "integrated"]);
        if rc == 0 {
            apply_steps.push(json!({"action": "cardwire_set", "mode": "integrated", "ok": true, "stdout": out.trim()}));
        } else {
            let e = format!("cardwire set integrated rc={rc}: {}{}", out.trim(), err.trim());
            apply_steps.push(json!({"action": "cardwire_set", "mode": "integrated", "ok": false, "error": e}));
            apply_err = Some(e);
        }
    }
    if apply_err.is_none() {
        let mode_text = fs::read_to_string(CARDWIRE_MODE_JSON).ok();
        let mode_json_mode = mode_text.as_deref().and_then(parse_mode_json);
        let live_mode = cardwire_get_mode();
        let mode_persisted = mode_json_mode
            .as_deref()
            .map(|m| m.eq_ignore_ascii_case("integrated"))
            .unwrap_or(false);
        let live_ok = live_mode
            .as_deref()
            .map(|m| m.eq_ignore_ascii_case("integrated"))
            .unwrap_or(false);
        apply_steps.push(json!({
            "action": "verify_mode",
            "mode_json": mode_json_mode,
            "mode_json_readable": mode_text.is_some(),
            "live_mode": live_mode,
            "ok": mode_persisted && live_ok,
        }));
        if !mode_persisted || !live_ok {
            apply_err = Some(format!(
                "modo Integrated não confirmado (mode.json={:?}, live={:?})",
                mode_json_mode, live_mode
            ));
        }
    }
    if let Some(e) = apply_err {
        let restore = restore_cardwire_previous(&previous, false);
        if cleanup_daemon {
            let _ = cmd_output("systemctl", &["stop", "cardwired.service"]);
        }
        return json!({
            "ok": false,
            "stage": "cardwire",
            "error": e,
            "steps": apply_steps,
            "rollback": restore,
        });
    }

    let write_res: Result<(), String> = (|| {
        write_atomic(&cw_path, &cw_text, 0o644)?;
        write_atomic(&dm_path, &dm_text, 0o644)?;
        write_atomic(profile_unit_path, &profile_unit_text, 0o644)?;
        Ok(())
    })();
    if let Err(e) = write_res {
        let mut warnings = Vec::new();
        let (_, dropin_steps) = restore_eco_dropins_and_reload(&previous, &mut warnings);
        let (_, extra_steps) = rollback_eco_extras(&previous, &mut warnings);
        let restore = restore_cardwire_previous(&previous, false);
        if cleanup_daemon {
            let _ = cmd_output("systemctl", &["stop", "cardwired.service"]);
        }
        return json!({
            "ok": false,
            "stage": "dropins",
            "error": e,
            "rollback": restore,
            "rollback_dropins": dropin_steps,
            "rollback_extras": extra_steps,
            "warnings": warnings,
        });
    }
    let (dr_rc, dr_out, dr_err) = cmd_output("systemctl", &["daemon-reload"]);
    let (en_rc, en_out, en_err) = cmd_output("systemctl", &["enable", "cardwired.service"]);
    let (pu_rc, pu_out, pu_err) = cmd_output("systemctl", &["enable", ECO_PROFILE_UNIT]);
    if dr_rc != 0 || en_rc != 0 || pu_rc != 0 {
        let mut warnings = Vec::new();
        let (_, dropin_steps) = restore_eco_dropins_and_reload(&previous, &mut warnings);
        let (_, extra_steps) = rollback_eco_extras(&previous, &mut warnings);
        let restore = restore_cardwire_previous(&previous, false);
        let (_, en_step) = restore_cardwired_enabled(&enabled_before);
        let (_, ac_step) = if active_before == "active" {
            restore_cardwired_active(&active_before)
        } else {
            let _ = cmd_output("systemctl", &["stop", "cardwired.service"]);
            (true, json!({"action": "stop_cardwired", "ok": true}))
        };
        return json!({
            "ok": false,
            "stage": "systemd",
            "error": format!(
                "daemon-reload rc={dr_rc} ({} {}) / enable cardwired rc={en_rc} ({} {}) / enable profile rc={pu_rc} ({} {})",
                dr_out.trim(), dr_err.trim(), en_out.trim(), en_err.trim(), pu_out.trim(), pu_err.trim()
            ),
            "rollback": restore,
            "rollback_dropins": dropin_steps,
            "rollback_extras": extra_steps,
            "rollback_enabled": en_step,
            "rollback_active": ac_step,
            "warnings": warnings,
        });
    }
    let asusd_patch_res = match apply_asusd_eco_patch() {
        Ok(v) => v,
        Err(e) => {
            let mut warnings = Vec::new();
            let (_, dropin_steps) = restore_eco_dropins_and_reload(&previous, &mut warnings);
            let (_, extra_steps) = rollback_eco_extras(&previous, &mut warnings);
            let restore = restore_cardwire_previous(&previous, false);
            let (_, en_step) = restore_cardwired_enabled(&enabled_before);
            let (_, ac_step) = if active_before == "active" {
                restore_cardwired_active(&active_before)
            } else {
                let _ = cmd_output("systemctl", &["stop", "cardwired.service"]);
                (true, json!({"action": "stop_cardwired", "ok": true}))
            };
            return json!({
                "ok": false,
                "stage": "asusd_ron",
                "error": e,
                "rollback": restore,
                "rollback_dropins": dropin_steps,
                "rollback_extras": extra_steps,
                "rollback_enabled": en_step,
                "rollback_active": ac_step,
                "warnings": warnings,
            });
        }
    };
    let mut stop_warning = Value::Null;
    if cleanup_daemon {
        let (src, sout, serr) = cmd_output("systemctl", &["stop", "cardwired.service"]);
        if src != 0 {
            stop_warning = json!(format!(
                "systemctl stop cardwired rc={src}: {} {}",
                sout.trim(),
                serr.trim()
            ));
        }
    }
    let state_doc = json!({
        "schema": 1,
        "managed_by": "asustuf-helper eco enable",
        "enabled": true,
        "enabled_epoch": now_epoch(),
        "root": root.to_string_lossy(),
        "dm_unit": dm_unit,
        "dropins": {
            "cardwired": cw_path.to_string_lossy(),
            "display_manager": dm_path.to_string_lossy(),
        },
        "applied": {
            "experimental_nvidia_block": "true",
            "battery_auto_switch": "false",
            "mode": "integrated",
            "asusd_ron_patch": asusd_patch_res,
            "eco_profile_unit": profile_unit_path.to_string_lossy(),
        },
        "previous": previous,
    });
    let state_text = serde_json::to_string_pretty(&state_doc).unwrap_or_else(|_| "{}".to_string()) + "\n";
    if let Err(e) = write_atomic(Path::new(ECO_STATE_FILE), &state_text, 0o644) {
        let mut warnings = Vec::new();
        let (_, dropin_steps) = restore_eco_dropins_and_reload(&previous, &mut warnings);
        let (_, extra_steps) = rollback_eco_extras(&previous, &mut warnings);
        let restore = restore_cardwire_previous(&previous, false);
        let (_, en_step) = restore_cardwired_enabled(&enabled_before);
        let (_, ac_step) = if active_before == "active" {
            restore_cardwired_active(&active_before)
        } else {
            let _ = cmd_output("systemctl", &["stop", "cardwired.service"]);
            (true, json!({"action": "stop_cardwired", "ok": true}))
        };
        return json!({
            "ok": false,
            "stage": "state_file",
            "error": e,
            "rollback": restore,
            "rollback_dropins": dropin_steps,
            "rollback_extras": extra_steps,
            "rollback_enabled": en_step,
            "rollback_active": ac_step,
            "warnings": warnings,
        });
    }
    let logged = append_eco_log(
        ECO_LOG_FILE,
        &format!(
            "eco enable ok dm={} active_before={} stopped_for_now={}",
            dm_unit, active_before, cleanup_daemon
        ),
    );
    json!({
        "ok": true,
        "changed": true,
        "already_enabled": false,
        "dm_unit": dm_unit,
        "dropins": {
            "cardwired": cw_path.to_string_lossy(),
            "display_manager": dm_path.to_string_lossy(),
        },
        "eco_profile_unit": profile_unit_path.to_string_lossy(),
        "asusd_patch": asusd_patch_res,
        "cardwired_enabled_before": enabled_before,
        "cardwired_active_before": active_before,
        "cardwired_stopped_for_now": cleanup_daemon,
        "warning": stop_warning,
        "state_file": ECO_STATE_FILE,
        "log": logged,
        "status": eco_status(root),
        "note": "Eco no boot ativado (opt-in): cardwired antes do display manager, perfil aplicado no início do boot (asusd sem trocas automáticas de platform_profile e sem tuning DC Quiet) e bloqueio da dGPU antes do login.",
    })
}

fn eco_disable(root: &Path, dry: bool) -> Value {
    let state = load_json(Path::new(ECO_STATE_FILE));
    let dm_unit = state_dm_unit(state.as_ref());
    let (cw_path, dm_path) = eco_dropin_paths(&dm_unit);
    let profile_unit_path = Path::new(ECO_PROFILE_COMPAT_PATH);
    if dry {
        let dropins_managed: Vec<Value> = [&cw_path, &dm_path, &profile_unit_path.to_path_buf()]
            .iter()
            .map(|p| {
                let exists = p.is_file();
                let managed = fs::read_to_string(p)
                    .ok()
                    .map(|c| c.contains(ECO_MARKER))
                    .unwrap_or(false);
                json!({"path": p.to_string_lossy(), "present": exists, "managed": managed})
            })
            .collect();
        let prev_summary = state
            .as_ref()
            .and_then(|s| s.get("previous"))
            .cloned()
            .unwrap_or(Value::Null);
        let state_present = state.is_some();
        return json!({
            "ok": true,
            "dry_run": true,
            "changed": false,
            "enabled": state_present,
            "state_present": state_present,
            "dm_unit": dm_unit,
            "dropins": dropins_managed,
            "previous": prev_summary,
            "would_actions": if state_present {
                json!([
                    "restaurar drop-ins anteriores (ou remover os gerenciados)",
                    "desabilitar/remover a unit asustuf-eco-profile.service",
                    "restaurar /etc/asusd/asusd.ron anterior e reiniciar o asusd",
                    "restaurar configs/modo do cardwire registrados em previous",
                    "restaurar cardwired enabled/active anteriores",
                    "remover /etc/asustuf-eco-boot.json",
                ])
            } else {
                json!(["nada a fazer: Eco no boot não está registrado (apenas drop-ins/unit com marcador gerenciado seriam removidos)"])
            },
        });
    }
    if let Err(e) = need_root("eco disable") {
        return e;
    }
    let Some(state_val) = state else {
        // Idempotente: sem estado, só remove drop-ins/unit órfãos que tenham NOSSO marcador.
        let mut removed: Vec<String> = Vec::new();
        let mut warnings: Vec<String> = Vec::new();
        let _ = cmd_output("systemctl", &["disable", ECO_PROFILE_UNIT]);
        for p in [&cw_path, &dm_path, &profile_unit_path.to_path_buf()] {
            if p.is_file() {
                let txt = fs::read_to_string(p).unwrap_or_default();
                if txt.contains(ECO_MARKER) {
                    match fs::remove_file(p) {
                        Ok(()) => removed.push(p.to_string_lossy().to_string()),
                        Err(e) => warnings.push(format!("{}: {e}", p.display())),
                    }
                    if p != profile_unit_path {
                        if let Some(parent) = p.parent() {
                            let _ = fs::remove_dir(parent);
                        }
                    }
                } else {
                    warnings.push(format!("{}: não gerenciado pelo eco enable (mantido)", p.display()));
                }
            }
        }
        if !removed.is_empty() {
            let _ = cmd_output("systemctl", &["daemon-reload"]);
            append_eco_log(ECO_LOG_FILE, "eco disable: estado ausente; drop-ins/unit órfãos gerenciados removidos");
        }
        return json!({
            "ok": true,
            "changed": !removed.is_empty(),
            "not_enabled": true,
            "state_present": false,
            "removed_orphan_dropins": removed,
            "warnings": warnings,
            "status": eco_status(root),
        });
    };
    let previous = match state_val.get("previous") {
        Some(p) if p.is_object() => p.clone(),
        _ => {
            return json!({
                "ok": false,
                "error": "estado /etc/asustuf-eco-boot.json sem 'previous'; restauração segura recusada",
            })
        }
    };
    let active_now = systemd_unit_state("is-active", "cardwired.service");
    let mut warnings: Vec<String> = Vec::new();
    let started_ok = if active_now != "active" {
        let s = cardwire_start();
        let ok = s["ok"] == true;
        if !ok {
            warnings.push(format!("cardwired não respondeu ao iniciar para o disable: {}", s["error"]));
        }
        ok
    } else {
        true
    };

    let mut steps: Vec<Value> = Vec::new();
    let (dropins_ok, dropin_steps) = restore_eco_dropins_and_reload(&previous, &mut warnings);
    if let Some(arr) = dropin_steps.as_array() {
        steps.extend(arr.iter().cloned());
    }
    // unit do perfil no boot e patch do asusd.ron
    let _ = cmd_output("systemctl", &["disable", ECO_PROFILE_UNIT]);
    let mut extras_ok = true;
    if let Some(entry) = previous.get("eco_profile_unit").filter(|v| v.is_object()) {
        let (uok, changed) = restore_file_entry(entry, &[ECO_PROFILE_COMPAT_PATH], &mut warnings);
        extras_ok = extras_ok && uok;
        steps.push(json!({"action": "restore_eco_profile_unit", "ok": uok, "changed": changed}));
    }
    if let Some(entry) = previous.get("asusd_ron").filter(|v| v.is_object()) {
        let (rok, changed) = restore_asusd_eco_previous(entry, &mut warnings);
        extras_ok = extras_ok && rok;
        steps.push(json!({"action": "restore_asusd_ron", "ok": rok, "changed": changed}));
    }
    let (dr2_rc, _, _) = cmd_output("systemctl", &["daemon-reload"]);
    steps.push(json!({"action": "daemon_reload_extras", "ok": dr2_rc == 0}));
    extras_ok = extras_ok && dr2_rc == 0;
    let cardwire_restore = restore_cardwire_previous(&previous, false);
    let cardwire_ok = cardwire_restore["ok"] == true;
    if let Some(arr) = cardwire_restore["warnings"].as_array() {
        for w in arr {
            if let Some(s) = w.as_str() {
                warnings.push(s.to_string());
            }
        }
    }
    steps.push(json!({"action": "restore_cardwire", "result": cardwire_restore}));

    let prev_enabled = previous
        .get("cardwired_enabled")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let prev_active = previous
        .get("cardwired_active")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let (enabled_ok, en_step) = restore_cardwired_enabled(&prev_enabled);
    if !enabled_ok {
        warnings.push(format!(
            "restauração do enabled do cardwired divergiu (antes={prev_enabled:?}, agora={:?})",
            en_step["after"]
        ));
    }
    steps.push(en_step);
    let (active_ok, ac_step) = restore_cardwired_active(&prev_active);
    if !active_ok {
        warnings.push(format!(
            "restauração do active do cardwired divergiu (antes={prev_active:?}, agora={:?})",
            ac_step["after"]
        ));
    }
    steps.push(ac_step);
    let service_ok = enabled_ok && active_ok;
    let all_ok = dropins_ok && extras_ok && cardwire_ok && service_ok && started_ok;
    if all_ok {
        match fs::remove_file(ECO_STATE_FILE) {
            Ok(()) => {}
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => warnings.push(format!("não foi possível remover {ECO_STATE_FILE}: {e}")),
        }
        append_eco_log(
            ECO_LOG_FILE,
            &format!(
                "eco disable ok dm={} previous_enabled={} previous_active={}",
                dm_unit, prev_enabled, prev_active
            ),
        );
        json!({
            "ok": true,
            "changed": true,
            "state_present": false,
            "dm_unit": dm_unit,
            "warnings": warnings,
            "steps": steps,
            "status": eco_status(root),
            "log": ECO_LOG_FILE,
        })
    } else {
        append_eco_log(
            ECO_LOG_FILE,
            &format!(
                "eco disable parcialmente falhou: dropins_ok={dropins_ok} extras_ok={extras_ok} cardwire_ok={cardwire_ok} service_ok={service_ok} started_ok={started_ok}"
            ),
        );
        json!({
            "ok": false,
            "changed": true,
            "state_present": true,
            "error": "disable não restaurou todo o estado; estado mantido para nova tentativa",
            "dropins_ok": dropins_ok,
            "extras_ok": extras_ok,
            "cardwire_ok": cardwire_ok,
            "service_ok": service_ok,
            "started_ok": started_ok,
            "warnings": warnings,
            "steps": steps,
            "status": eco_status(root),
        })
    }
}

fn policy_auto_cmd(root: &Path, rest: &[&str]) -> Value {
    let sub = rest.first().copied().unwrap_or("status");
    let dry = rest.contains(&"--dry-run");
    match sub {
        "status" => policy_auto_status(root),
        "enable" => {
            let unit_path = Path::new("/etc/systemd/system").join(POLICY_UNIT);
            let unit_text = policy_unit_text(root);
            if dry {
                let existing_foreign = fs::read_to_string(&unit_path)
                    .ok()
                    .map(|t| !t.contains(POLICY_UNIT_MARKER))
                    .unwrap_or(false);
                return json!({
                    "ok": true,
                    "dry_run": true,
                    "changed": false,
                    "unit": POLICY_UNIT,
                    "unit_path": unit_path.to_string_lossy(),
                    "unit_content": unit_text,
                    "unit_exists_foreign": existing_foreign,
                    "planned_actions": [
                        "instalar /etc/systemd/system/asustuf-policy.service (unit gerada para este root)",
                        "systemctl daemon-reload",
                        "systemctl enable --now asustuf-policy.service",
                        "registrar estado em /etc/asustuf-policy-auto.json",
                    ],
                    "status": policy_auto_status(root),
                });
            }
            if let Err(e) = need_root("policy auto enable") {
                return e;
            }
            if let Ok(cur) = fs::read_to_string(&unit_path) {
                if !cur.contains(POLICY_UNIT_MARKER) {
                    return json!({
                        "ok": false,
                        "error": format!(
                            "{} existe e não foi criado pelo asustuf-helper; recusando sobrescrever",
                            unit_path.display()
                        ),
                    });
                }
            }
            if let Err(e) = write_atomic(&unit_path, &unit_text, 0o644) {
                return json!({"ok": false, "stage": "unit", "error": e});
            }
            let (dr_rc, dr_out, dr_err) = cmd_output("systemctl", &["daemon-reload"]);
            if dr_rc != 0 {
                return json!({
                    "ok": false,
                    "stage": "daemon-reload",
                    "error": format!("rc={dr_rc}: {} {}", dr_out.trim(), dr_err.trim()),
                });
            }
            let (en_rc, en_out, en_err) = cmd_output("systemctl", &["enable", "--now", POLICY_UNIT]);
            if en_rc != 0 {
                return json!({
                    "ok": false,
                    "stage": "enable",
                    "error": format!(
                        "systemctl enable --now rc={en_rc}: {} {}",
                        en_out.trim(),
                        en_err.trim()
                    ),
                });
            }
            let mut active_state = systemd_unit_state("is-active", POLICY_UNIT);
            for _ in 0..10 {
                if active_state == "active" {
                    break;
                }
                thread::sleep(Duration::from_millis(200));
                active_state = systemd_unit_state("is-active", POLICY_UNIT);
            }
            let status = policy_auto_status(root);
            let state_doc = json!({
                "schema": 1,
                "managed_by": "asustuf-helper policy auto enable",
                "enabled": true,
                "enabled_epoch": now_epoch(),
                "root": root.to_string_lossy(),
                "unit": POLICY_UNIT,
                "unit_path": unit_path.to_string_lossy(),
            });
            let state_text =
                serde_json::to_string_pretty(&state_doc).unwrap_or_else(|_| "{}".to_string()) + "\n";
            let _ = write_atomic(Path::new(POLICY_AUTO_STATE_JSON), &state_text, 0o644);
            let logged = append_eco_log(
                POLICY_LOG_FILE,
                &format!(
                    "policy auto enable: enabled={} active={}",
                    status["enabled"], active_state
                ),
            );
            let ok = status["enabled"] == true && active_state == "active";
            json!({
                "ok": ok,
                "changed": true,
                "unit": POLICY_UNIT,
                "unit_path": unit_path.to_string_lossy(),
                "enabled": status["enabled"],
                "active_state": active_state,
                "status": status,
                "log": logged,
                "note": "Política automática ativada (opt-in). Desative antes de rodar eco-boot/battery-test/night-lab.",
            })
        }
        "disable" => {
            let unit_path = Path::new("/etc/systemd/system").join(POLICY_UNIT);
            let unit_text = fs::read_to_string(&unit_path).ok();
            let managed_unit = unit_text
                .as_deref()
                .map(|t| t.contains(POLICY_UNIT_MARKER))
                .unwrap_or(false);
            if dry {
                return json!({
                    "ok": true,
                    "dry_run": true,
                    "changed": false,
                    "unit": POLICY_UNIT,
                    "unit_path": unit_path.to_string_lossy(),
                    "unit_managed_by_helper": managed_unit,
                    "planned_actions": [
                        "systemctl disable --now asustuf-policy.service",
                        "remover /etc/systemd/system/asustuf-policy.service somente se criado pelo helper",
                        "systemctl daemon-reload",
                        "remover /etc/asustuf-policy-auto.json e /var/lib/asustuf-policy/state.json",
                    ],
                    "status": policy_auto_status(root),
                });
            }
            if let Err(e) = need_root("policy auto disable") {
                return e;
            }
            let (dis_rc, dis_out, dis_err) = cmd_output("systemctl", &["disable", "--now", POLICY_UNIT]);
            let mut removed_unit = false;
            let mut remove_err = Value::Null;
            if managed_unit {
                match fs::remove_file(&unit_path) {
                    Ok(()) => removed_unit = true,
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                    Err(e) => remove_err = json!(format!("remover {}: {e}", unit_path.display())),
                }
            }
            let (dr_rc, _, _) = cmd_output("systemctl", &["daemon-reload"]);
            let _ = fs::remove_file(POLICY_AUTO_STATE_JSON);
            let _ = fs::remove_file(POLICY_RUNTIME_STATE_FILE);
            let _ = cmd_output("systemctl", &["reset-failed", POLICY_UNIT]);
            let status = policy_auto_status(root);
            let ok = status["enabled"] != true && status["active"] != true;
            let logged = append_eco_log(
                POLICY_LOG_FILE,
                &format!(
                    "policy auto disable: rc={dis_rc} removed_unit={removed_unit} enabled={} active={}",
                    status["enabled"], status["active"]
                ),
            );
            json!({
                "ok": ok,
                "changed": true,
                "unit": POLICY_UNIT,
                "removed_unit": removed_unit,
                "remove_error": remove_err,
                "disable_rc": dis_rc,
                "disable_stdout": dis_out.trim(),
                "disable_stderr": dis_err.trim(),
                "daemon_reload_rc": dr_rc,
                "status": status,
                "log": logged,
            })
        }
        other => json!({
            "ok": false,
            "error": format!("subcomando inválido: {other}"),
            "usage": "policy auto status|enable [--dry-run]|disable [--dry-run]",
        }),
    }
}

fn asus_profile_set(profile: &str, guard_d3cold: bool) -> Value {
    if !["Quiet", "Balanced", "Performance"].contains(&profile) {
        return json!({"ok": false, "error": format!("perfil invalido: {profile}")});
    }
    let current = read_trim("/sys/firmware/acpi/platform_profile").unwrap_or_default();
    if current.eq_ignore_ascii_case(profile) {
        return json!({
            "ok": true,
            "rc": 0,
            "profile": profile,
            "skipped": "already_current",
            "platform_profile": current,
        });
    }
    if guard_d3cold {
        if let Some(ps) = dgpu_power_state() {
            if ps.eq_ignore_ascii_case("d3cold") {
                return json!({
                    "ok": true,
                    "rc": 0,
                    "profile": profile,
                    "skipped": "d3cold_preservado",
                    "platform_profile": current,
                    "dgpu_power_state": ps,
                    "warning": format!(
                        "perfil {profile} não aplicado agora: escrever platform_profile com a dGPU em D3cold acorda a dGPU por ~22 s (limitação ACPI/firmware); será aplicado no próximo boot/Eco"
                    ),
                });
            }
        }
    }
    let (rc, out, err) = cmd_output("asusctl", &["profile", "set", profile]);
    thread::sleep(Duration::from_millis(450));
    let manual = manual_state_load_v2(&manual_snapshot_path());
    let target_manual = manual["profiles"].get(profile).cloned().unwrap_or(Value::Null);
    let target_manual_active = target_manual.get("active").and_then(|v| v.as_bool()).unwrap_or(false);
    let manual_reapply = if target_manual_active {
        let tuning_enable = manual_tuning_set(true);
        thread::sleep(Duration::from_millis(120));
        let mut attrs_res = Vec::new();
        if let Some(vals) = target_manual.get("values") {
            if vals.is_object() {
                attrs_res = manual_restore_values(vals);
            }
        }
        let mut curves_res = Vec::new();
        if let Some(curves) = target_manual.get("curves") {
            for fan in ["cpu", "gpu"] {
                let c = &curves[fan];
                let temps: Vec<i64> = c.get("temps").and_then(|v| v.as_array()).map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
                let pcts: Vec<i64> = c.get("pcts").and_then(|v| v.as_array()).map(|a| a.iter().filter_map(|x| x.as_i64()).collect()).unwrap_or_default();
                let en = c.get("enabled").and_then(|v| v.as_bool()).unwrap_or(false);
                if temps.len() == 8 && pcts.len() == 8 {
                    curves_res.push(manual_apply_curve_pct(profile, fan, &temps, &pcts, en));
                }
            }
        }
        let tuning_disable = manual_tuning_set(false);
        json!({"applied": true, "tuning_enable": tuning_enable, "tuning_disable": tuning_disable, "attrs": attrs_res, "curves": curves_res})
    } else {
        let tuning = manual_tuning_set(true);
        let (rc2, o2, e2) = cmd_output("asusctl", &["profile", "set", profile]);
        thread::sleep(Duration::from_millis(250));
        json!({"applied": false, "tuning": tuning, "profile_set_again": {"rc": rc2, "stdout": o2.trim(), "stderr": e2.trim()}})
    };
    json!({
        "ok": rc == 0,
        "rc": rc,
        "profile": profile,
        "stdout": out.trim(),
        "stderr": err.trim(),
        "manual_reapply": manual_reapply,
        "platform_profile": read_trim("/sys/firmware/acpi/platform_profile"),
    })
}

fn cardwire_mode_lower() -> String {
    let cw = cardwire_state();
    cw["mode_lower"]
        .as_str()
        .map(|s| s.to_ascii_lowercase())
        .or_else(|| cw["mode"].as_str().map(|s| s.to_ascii_lowercase()))
        .unwrap_or_default()
}

fn policy_auto_is_enabled(root: &Path) -> bool {
    let st = policy_auto_status(root);
    st["enabled"].as_bool() == Some(true) || st["active"].as_bool() == Some(true)
}

fn step_record(steps: &mut Vec<Value>, action: &str, result: Value) -> bool {
    let ok = result.get("ok").and_then(|v| v.as_bool()) == Some(true);
    steps.push(json!({"action": action, "ok": ok, "result": result}));
    ok
}

fn gpu_mode_status(root: &Path) -> Value {
    let auto = policy_auto_status(root);
    let auto_enabled = auto["enabled"].as_bool() == Some(true);
    let panel = panel_mux_state();
    let cw_mode = cardwire_mode_lower();
    let mode = if auto_enabled {
        "optimized"
    } else if panel == "dgpu" {
        "ultimate"
    } else if cw_mode == "integrated" {
        "eco"
    } else {
        "standard"
    };
    json!({
        "ok": true,
        "mode": mode,
        "policy_auto_enabled": auto_enabled,
        "policy_auto_active": auto["active"].as_bool().unwrap_or(false),
        "panel_mux": panel,
        "cardwire_mode": cw_mode,
        "ac_online": ac_online(),
        "active": {
            "ultimate": mode == "ultimate",
            "standard": mode == "standard",
            "eco": mode == "eco",
            "optimized": mode == "optimized",
        },
    })
}

fn disable_policy_auto_for_gpu_mode(root: &Path) -> Result<Option<Value>, Value> {
    let st = policy_auto_status(root);
    if st["enabled"].as_bool() == Some(true) || st["active"].as_bool() == Some(true) {
        let r = policy_auto_cmd(root, &["disable"]);
        if r["ok"].as_bool() != Some(true) {
            return Err(json!({"ok": false, "stage": "policy_auto_disable", "result": r}));
        }
        Ok(Some(r))
    } else {
        Ok(None)
    }
}

fn gpu_mode_set(root: &Path, target: &str) -> Value {
    if let Err(e) = need_root("gpu-mode set") {
        return e;
    }
    let mut steps: Vec<Value> = Vec::new();
    match target {
        "ultimate" => {
            match disable_policy_auto_for_gpu_mode(root) {
                Ok(Some(dis)) => { step_record(&mut steps, "policy_auto_disable", dis); }
                Ok(None) => {}
                Err(e) => return e,
            }
            let cw = cardwire_mode_lower();
            let cw_blocked = cardwire_state()["dgpu_blocked"].as_bool() == Some(true);
            if cw == "integrated" || cw_blocked {
                let r = cardwire_set("hybrid");
                if !step_record(&mut steps, "cardwire_hybrid", r.clone()) {
                    return json!({"ok": false, "stage": "cardwire_hybrid", "steps": steps, "result": r, "state": gpu_mode_status(root)});
                }
            }
            if panel_mux_state() != "dgpu" {
                let sw = mux_switch(root, "dgpu");
                if !step_record(&mut steps, "mux_switch_dgpu", sw.clone()) {
                    return json!({"ok": false, "stage": "mux_switch_dgpu", "steps": steps, "result": sw, "state": gpu_mode_status(root)});
                }
            }
        }
        "standard" => {
            match disable_policy_auto_for_gpu_mode(root) {
                Ok(Some(dis)) => { step_record(&mut steps, "policy_auto_disable", dis); }
                Ok(None) => {}
                Err(e) => return e,
            }
            if panel_mux_state() == "dgpu" {
                let sw = mux_switch(root, "igpu");
                if !step_record(&mut steps, "mux_switch_igpu", sw.clone()) {
                    return json!({"ok": false, "stage": "mux_switch_igpu", "steps": steps, "result": sw, "state": gpu_mode_status(root)});
                }
            }
            let cw = cardwire_mode_lower();
            let cw_blocked = cardwire_state()["dgpu_blocked"].as_bool() == Some(true);
            if cw != "hybrid" || cw_blocked {
                let r = cardwire_set("hybrid");
                if !step_record(&mut steps, "cardwire_hybrid", r.clone()) {
                    return json!({"ok": false, "stage": "cardwire_hybrid", "steps": steps, "result": r, "state": gpu_mode_status(root)});
                }
            }
        }
        "eco" => {
            match disable_policy_auto_for_gpu_mode(root) {
                Ok(Some(dis)) => { step_record(&mut steps, "policy_auto_disable", dis); }
                Ok(None) => {}
                Err(e) => return e,
            }
            if panel_mux_state() == "dgpu" {
                let sw = mux_switch(root, "igpu");
                if !step_record(&mut steps, "mux_switch_igpu", sw.clone()) {
                    return json!({"ok": false, "stage": "mux_switch_igpu", "steps": steps, "result": sw, "state": gpu_mode_status(root)});
                }
            }
            let cw = cardwire_mode_lower();
            let cw_blocked = cardwire_state()["dgpu_blocked"].as_bool() == Some(true);
            if cw != "integrated" || !cw_blocked {
                let r = cardwire_set("integrated");
                if !step_record(&mut steps, "cardwire_integrated", r.clone()) {
                    return json!({"ok": false, "stage": "cardwire_integrated", "steps": steps, "result": r, "state": gpu_mode_status(root)});
                }
            }
        }
        "optimized" => {
            let st = policy_auto_status(root);
            if st["enabled"].as_bool() != Some(true) || st["active"].as_bool() != Some(true) {
                let r = policy_auto_cmd(root, &["enable"]);
                if !step_record(&mut steps, "policy_auto_enable", r.clone()) {
                    return json!({"ok": false, "stage": "policy_auto_enable", "steps": steps, "result": r, "state": gpu_mode_status(root)});
                }
            }
            let applied = policy_execute(root, "auto");
            if !step_record(&mut steps, "policy_apply", applied.clone()) {
                return json!({"ok": false, "stage": "policy_apply", "steps": steps, "result": applied, "state": gpu_mode_status(root)});
            }
        }
        _ => {
            return json!({"ok": false, "error": format!("modo inválido: {target}"), "usage": "gpu-mode set <ultimate|standard|eco|optimized>"});
        }
    }
    let state = gpu_mode_status(root);
    json!({
        "ok": state["mode"].as_str() == Some(target),
        "mode": target,
        "state": state,
        "steps": steps,
    })
}

fn gpu_mode_auto_mux(root: &Path, target: &str) -> Value {
    if let Err(e) = need_root("gpu-mode auto-mux") {
        return e;
    }
    if !policy_auto_is_enabled(root) {
        return json!({"ok": false, "error": "modo Otimizado não está ativo"});
    }
    match target {
        "dgpu" => {
            if !ac_online() {
                return json!({"ok": false, "error": "auto-mux dgpu só é permitido na tomada"});
            }
            let mut steps: Vec<Value> = Vec::new();
            let cw = cardwire_mode_lower();
            if cw != "hybrid" {
                let r = cardwire_set("hybrid");
                if r["ok"].as_bool() != Some(true) {
                    return json!({"ok": false, "stage": "cardwire_hybrid", "cardwire_mode": cw, "result": r});
                }
                step_record(&mut steps, "cardwire_hybrid", r);
            }
            if panel_mux_state() == "dgpu" {
                return json!({"ok": true, "changed": false, "target": "dgpu", "panel_mux": "dgpu", "steps": steps});
            }
            let sw = mux_switch(root, "dgpu");
            json!({"ok": sw["ok"] == true, "changed": true, "target": "dgpu", "panel_mux": panel_mux_state(), "mux": sw, "steps": steps})
        }
        "igpu" => {
            if panel_mux_state() == "igpu" {
                return json!({"ok": true, "changed": false, "target": "igpu", "panel_mux": "igpu"});
            }
            let sw = mux_switch(root, "igpu");
            json!({"ok": sw["ok"] == true, "changed": true, "target": "igpu", "panel_mux": panel_mux_state(), "mux": sw})
        }
        _ => json!({"ok": false, "error": "uso: gpu-mode auto-mux <dgpu|igpu>"}),
    }
}

fn gpu_mode_cmd(root: &Path, rest: &[&str]) -> Value {
    match rest.first().copied().unwrap_or("status") {
        "status" => gpu_mode_status(root),
        "set" => gpu_mode_set(root, rest.get(1).copied().unwrap_or("")),
        "auto-mux" => gpu_mode_auto_mux(root, rest.get(1).copied().unwrap_or("")),
        other => json!({
            "ok": false,
            "error": format!("subcomando inválido: {other}"),
            "usage": "gpu-mode status|set <ultimate|standard|eco|optimized>|auto-mux <dgpu|igpu>",
        }),
    }
}

fn policy_plan(simulate_ac: &str, _root: &Path) -> (Value, bool, &'static str) {
    let actual_ac = ac_online();
    let ac = match simulate_ac {
        "auto" => actual_ac,
        "1" | "true" | "ac" => true,
        "0" | "false" | "battery" => false,
        _ => actual_ac,
    };
    let panel = panel_mux_state();
    // "simulated" só quando a fonte efetiva difere da real (ex.: --simulate-ac 0
    // na bateria é o plano real; --simulate-ac 0 na tomada é simulação).
    let is_sim = ac != actual_ac;
    let mut steps: Vec<Value> = Vec::new();
    let policy_name;
    if ac {
        policy_name = "optimized-ac";
        // Modo Otimizado na tomada: base Standard (iGPU conduz a tela; dGPU
        // sob demanda em Hybrid). Se o painel estava em dgpu, volta para a
        // iGPU; o vigia de jogos do daemon troca para dgpu quando um jogo roda.
        if panel == "dgpu" {
            steps.push(json!({"action": "mux_switch", "target": "igpu", "reason": "baseline do modo Otimizado (tela na iGPU)"}));
        }
        steps.push(json!({"action": "asus_profile", "profile": "Performance"}));
        steps.push(json!({"action": "cardwire", "mode": "hybrid"}));
    } else {
        policy_name = "optimized-battery";
        // Em bateria: painel na iGPU, perfil Quiet antes do bloqueio. O helper
        // preserva D3cold (não escreve platform_profile se a dGPU já estiver em
        // D3cold) e o early-return evita reaplicar quando já está no alvo.
        if panel == "dgpu" {
            steps.push(json!({"action": "mux_switch", "target": "igpu"}));
        }
        steps.push(json!({"action": "asus_profile", "profile": "Quiet"}));
        steps.push(json!({"action": "cardwire", "mode": "integrated"}));
    }
    if is_sim {
        for s in steps.iter_mut() {
            if let Some(obj) = s.as_object_mut() {
                obj.insert("simulated".into(), Value::Bool(true));
            }
        }
    }
    let plan = json!({
        "ok": true,
        "policy": policy_name,
        "ac_online": ac,
        "ac_simulated": is_sim,
        "actual_ac_online": actual_ac,
        "panel_mux": panel,
        "steps": steps,
        "d3cold_guard": true,
        "note": "Politica nao altera dgpu_disable/gpu_mux_mode do firmware; bloqueio e por cardwire e a troca do MUX e feita pelo driver quando necessario. Em D3cold a troca de platform_profile e adiada (evita acordar a dGPU ~22s).",
    });
    (plan, actual_ac, if ac { "Performance" } else { "Quiet" })
}

fn policy_execute(root: &Path, simulate_ac: &str) -> Value {
    if simulate_ac != "auto" {
        return json!({"ok": false, "error": "execute nao aceita --simulate-ac; use --dry-run"});
    }
    let (plan, _ac, _profile) = policy_plan("auto", root);
    let mut results = Vec::new();
    let mut all_ok = true;
    let mut deferred: Vec<String> = Vec::new();
    if let Some(steps) = plan["steps"].as_array() {
        for st in steps {
            let action = st["action"].as_str().unwrap_or("");
            let r = match action {
                "mux_switch" => {
                    let target = st["target"].as_str().unwrap_or("igpu");
                    if panel_mux_state() == target {
                        json!({"ok": true, "skipped": "already_in_mux", "panel_mux": panel_mux_state()})
                    } else {
                        mux_switch(root, target)
                    }
                }
                "cardwire" => cardwire_set(st["mode"].as_str().unwrap_or("hybrid")),
                "asus_profile" => asus_profile_set(st["profile"].as_str().unwrap_or("Balanced"), true),
                _ => json!({"ok": true, "skipped": true, "action": action}),
            };
            if r["ok"] != true {
                all_ok = false;
            }
            if r["skipped"].as_str() == Some("d3cold_preservado") {
                deferred.push(format!(
                    "{} (atual={})",
                    st["profile"].as_str().unwrap_or("?"),
                    r["platform_profile"].as_str().unwrap_or("?")
                ));
            }
            results.push(json!({"step": st, "result": r}));
            if !all_ok {
                break;
            }
        }
    }
    json!({
        "ok": all_ok,
        "plan": plan,
        "results": results,
        "deferred_d3cold": deferred,
    })
}

fn selftest(root: &Path) -> Value {
    let abi = module_abi(root);
    let driver = nvidia_driver_version();
    let mut checks = serde_json::Map::new();
    checks.insert("root".into(), json!(is_root()));
    let model = read_trim("/sys/class/dmi/id/product_name").unwrap_or_default();
    checks.insert("model_fx507vv".into(), json!(model.contains("FX507VV")));
    checks.insert("module_abi_ok".into(), json!(driver.is_some() && driver == abi));
    let drv = driver_root(root);
    let local_ko = drv.join("kernel/asustufmux.ko").is_file();
    // No layout DKMS (pacote) o .ko não fica na árvore do projeto; aceita
    // também o módulo instalado no kernel atual via modinfo.
    let modinfo_ok = cmd_output("modinfo", &["asustufmux"]).0 == 0;
    checks.insert("kernel_module_built".into(), json!(local_ko || modinfo_ok));
    let drv_scripts = ["asustuf-mux-preflight", "asustuf-mux-switch", "asustuf-mux-status"]
        .iter().all(|s| drv.join("bin").join(s).is_file());
    let sw_scripts = ["asustuf-gamevisual", "asustuf-build-tools", "asustuf-brightness"]
        .iter().all(|s| root.join("bin").join(s).is_file());
    checks.insert("scripts".into(), json!(drv_scripts && sw_scripts));
    checks.insert("tools_built".into(), json!(root.join("build/drm-lut").is_file() && root.join("build/mk-icc").is_file()));
    let idx = gamevisual_modes(root);
    let nmodes = idx["modes"].as_array().map(|a| a.len()).unwrap_or(0);
    checks.insert("gamevisual_profiles_10".into(), json!(nmodes == 10));
    let (crc, _, _) = cmd_output("cardwire", &["--version"]);
    checks.insert("cardwire_bin_ok".into(), json!(crc == 0));
    // O Easy Effects é Flatpak de usuário; como root, 'flatpak info' não o enxerga.
    let ee_dir = desktop_home().join(".local/share/flatpak/app/com.github.wwmm.easyeffects");
    let ee_presets = audio_basic();
    let ee_ok = ee_dir.is_dir()
        || !ee_presets["output_presets"].as_array().map(|a| a.is_empty()).unwrap_or(true);
    checks.insert("easyeffects_flatpak".into(), json!(ee_ok));
    let wake = wake_checks(is_root());
    checks.insert("wake_ok".into(), json!(wake["ok"] == true));
    checks.insert("panel_mux_igpu".into(), json!(panel_mux_state() == "igpu"));
    checks.insert("asustufmux_unloaded".into(), json!(!module_loaded()));
    let ok = checks.values().all(|v| v == true) && wake["ok"] == true;
    json!({
        "ok": ok,
        "checks": checks,
        "model": model,
        "bios": read_trim("/sys/class/dmi/id/bios_version"),
        "kernel": read_trim("/proc/sys/kernel/osrelease"),
        "nvidia_driver": driver,
        "module_abi": abi,
        "n_gpu_modes": nmodes,
        "wake": wake,
    })
}

fn dispatch_command(root: &Path, cmd: &str, rest: &[&str]) -> Value {
    let root = root.to_path_buf();
    if is_admin_command(cmd, rest) && !admin_authorized() {
        json!({
            "ok": false,
            "requires_auth": true,
            "error": format!("operação '{cmd}' exige autenticação de administrador (use asustuf-admin via pkexec)"),
        })
    } else if requires_supported_model(cmd, rest) && !model_is_supported() {
        json!({
            "ok": false,
            "model_supported": false,
            "error": format!(
                "modelo {:?} não validado (suporte atual: {}); operação '{cmd}' bloqueada para evitar chamada incorreta de hardware",
                current_model_name(), SUPPORTED_MODEL
            ),
        })
    } else {
        match cmd {
        "status" => status_snapshot(&root, is_root()),
        "selftest" => selftest(&root),
        "wake-check" => wake_checks(is_root()),
        "mux" => match rest.first().copied() {
            Some("preflight") => {
                let script = driver_root(&root).join("bin/asustuf-mux-preflight");
                let (rc, o, e) = cmd_output(script.to_str().unwrap_or(""), &[]);
                json!({"ok": rc == 0, "rc": rc, "stdout": o, "stderr": e})
            }
            Some("status") => {
                let script = driver_root(&root).join("bin/asustuf-mux-status");
                let (rc, o, e) = cmd_output(script.to_str().unwrap_or(""), &[]);
                json!({"ok": rc == 0, "rc": rc, "stdout": o, "stderr": e, "panel_mux": panel_mux_state()})
            }
            Some("switch") => {
                let target = rest.get(1).copied().unwrap_or("");
                mux_switch(&root, target)
            }
            _ => json!({"ok": false, "error": "uso: mux preflight|status|switch <dgpu|igpu>"}),
        },
        "brightness" => brightness_cmd(&root, rest),
        "keyboard-rgb" => keyboard_rgb_cmd(&root, rest),
        "cpu-cores" => cpu_cores_cmd(&root, rest),
        "eco-refresh" => eco_refresh_cmd(rest),
        "modern-standby" => modern_standby_cmd(rest),
        "power-sync" => power_sync_cmd(&root, rest),
        "gpu-mode" => gpu_mode_cmd(&root, rest),
        "manual" => manual_mode_cmd(rest),
        "shortcut" => shortcut_cmd(rest),
        "cardwire" => match rest.first().copied() {
            Some("status") => json!({"ok": true, "state": cardwire_state(), "panel_mux": panel_mux_state()}),
            Some("start") => {
                if let Err(e) = need_root("cardwire start") { e } else { cardwire_start() }
            }
            Some("stop") => {
                if let Err(e) = need_root("cardwire stop") { e } else { cardwire_stop() }
            }
            Some("set") => {
                if let Err(e) = need_root("cardwire set") { e } else { cardwire_set(rest.get(1).copied().unwrap_or("")) }
            }
            _ => json!({"ok": false, "error": "uso: cardwire start|stop|status|set <integrated|hybrid>"}),
        },
        "profile" => match rest.first().copied() {
            Some("set") => {
                if let Err(e) = need_root("profile set") {
                    e
                } else {
                    asus_profile_set(rest.get(1).copied().unwrap_or(""), false)
                }
            }
            Some("get") | None => json!({
                "ok": true,
                "platform_profile": read_trim("/sys/firmware/acpi/platform_profile"),
                "choices": read_trim("/sys/firmware/acpi/platform_profile_choices"),
                "ppd": ppd_get(),
                "asusctl": cmd_output("asusctl", &["profile", "get"]).1.trim(),
            }),
            _ => json!({"ok": false, "error": "uso: profile get | profile set <Quiet|Balanced|Performance>"}),
        },
        "eco" => match rest.first().copied() {
            Some("status") | None => eco_status(&root),
            Some("enable") => eco_enable(&root, rest.contains(&"--dry-run")),
            Some("disable") => eco_disable(&root, rest.contains(&"--dry-run")),
            Some("apply-boot-profile") => eco_apply_boot_profile(),
            Some(other) => json!({
                "ok": false,
                "error": format!("subcomando eco inválido: {other}"),
                "usage": "eco status|enable [--dry-run]|disable [--dry-run]|apply-boot-profile",
            }),
        },
        "policy" if rest.first() == Some(&"auto") => policy_auto_cmd(&root, &rest[1..]),
        "policy" => {
            let dry = rest.contains(&"--dry-run") || !rest.contains(&"--execute");
            let mut sim = "auto";
            let mut j = 0;
            while j < rest.len() {
                if rest[j] == "--simulate-ac" && j + 1 < rest.len() {
                    sim = rest[j + 1];
                    j += 2;
                } else {
                    j += 1;
                }
            }
            if dry {
                let (plan, _, _) = policy_plan(sim, &root);
                plan
            } else if let Err(e) = need_root("policy --execute") {
                e
            } else {
                policy_execute(&root, sim)
            }
        }
        _ => json!({
            "ok": false,
            "error": "comando desconhecido",
            "usage": "asustuf-helper [--root DIR] status|selftest|wake-check|mux ...|gpu-mode ...|brightness ...|keyboard-rgb ...|cpu-cores ...|cardwire ...|eco ...|policy auto ...|policy ...",
        }),
        }
    }
}

fn main() {
    let args: Vec<String> = env::args().collect();
    // asustuf-admin executado como usuário comum = cliente da sessão administrativa.
    if invoked_as_admin() && !is_root() {
        let out = session_client(&args);
        println!("{}", serde_json::to_string_pretty(&out).unwrap_or_else(|_| "{}".into()));
        if out.get("ok").and_then(|v| v.as_bool()) != Some(true) {
            std::process::exit(1);
        }
        return;
    }
    let mut root = root_dir();
    let mut i = 1;
    while i < args.len() {
        if args[i] == "--root" && i + 1 < args.len() {
            root = PathBuf::from(&args[i + 1]);
            i += 2;
        } else {
            break;
        }
    }
    let root = fs::canonicalize(&root).unwrap_or(root);
    let cmd = args.get(i).map(|s| s.as_str()).unwrap_or("");
    let rest: Vec<&str> = args.iter().skip(i + 1).map(|s| s.as_str()).collect();
    if cmd == "__session-daemon" {
        if !is_root() {
            println!("{}", json!({"ok": false, "error": "__session-daemon exige root"}));
            std::process::exit(1);
        }
        let mut uid: Option<u32> = None;
        let mut socket = String::new();
        let mut idle: u64 = SESSION_MAX_SECS;
        let mut j = 0;
        while j < rest.len() {
            match rest[j] {
                "--uid" => {
                    uid = rest.get(j + 1).and_then(|s| s.parse().ok());
                    j += 2;
                }
                "--socket" => {
                    socket = rest.get(j + 1).copied().unwrap_or("").to_string();
                    j += 2;
                }
                "--idle" => {
                    idle = rest.get(j + 1).and_then(|s| s.parse().ok()).unwrap_or(SESSION_MAX_SECS);
                    j += 2;
                }
                _ => j += 1,
            }
        }
        match uid {
            Some(u) if !socket.is_empty() => std::process::exit(run_session_daemon(&root, u, &socket, idle)),
            _ => {
                println!("{}", json!({"ok": false, "error": "uso: __session-daemon --uid N --socket CAMINHO [--idle SEG]"}));
                std::process::exit(1);
            }
        }
    }
    let out = dispatch_command(&root, cmd, &rest);
    if invoked_as_admin() && is_root()
        && out.get("ok").and_then(|v| v.as_bool()) == Some(true)
        && env::var_os("PKEXEC_UID").is_some()
    {
        ensure_session_daemon();
    }
    println!("{}", serde_json::to_string_pretty(&out).unwrap_or_else(|_| "{}".into()));
    let ok = out.get("ok").and_then(|v| v.as_bool()).unwrap_or(false);
    if !ok {
        std::process::exit(1);
    }
}
