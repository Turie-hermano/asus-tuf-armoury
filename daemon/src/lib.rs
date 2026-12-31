//! Núcleo compartilhado entre `asustufd` (daemon de sessão) e `asustuf-helper` (root).
//!
//! Tudo aqui é leitura de sysfs/proc ou chamada de utilitários do projeto; nenhuma
//! operação mutante de hardware é feita nesta biblioteca.  Mutações ficam no helper
//! e nos scripts já validados (`asustuf-mux-switch`, `cardwire`, `asusctl`).

use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::env;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};

pub mod asusctl;
pub mod modern_standby;
pub mod mux;
pub mod processes;
pub mod shortcut;

pub const EXPECTED_DSDT_SHA256: &str =
    "8989e1958c844c6442df9404b2b826c9c6698fee0069c007719cdf55c8bf5c1f";
pub const DSDT_OVERRIDE_PATH: &str = "/etc/initcpio/acpi_override/dsdt.aml";

/// Eco no boot persistente (opt-in): estado próprio, separado do snapshot de teste
/// em `/var/lib/asustuf-eco-boot/`. O estado fica em /etc legível para `eco status`.
pub const ECO_STATE_FILE: &str = "/etc/asustuf-eco-boot.json";
pub const ECO_LOG_FILE: &str = "/var/log/asustuf-eco/eco-boot.log";
pub const ECO_DROPIN_NAME: &str = "10-asustuf-eco-boot.conf";
pub const ECO_MARKER: &str = "Gerenciado por asustuf-helper eco enable";
pub const CARDWIRE_MODE_JSON: &str = "/var/lib/cardwire/mode.json";
pub const ASUSD_RON_PATH: &str = "/etc/asusd/asusd.ron";
pub const ECO_PROFILE_UNIT: &str = "asustuf-eco-profile.service";
pub const ECO_PROFILE_COMPAT_PATH: &str =
    "/etc/systemd/system/asustuf-eco-profile.service";

/// Política automática AC↔bateria (opt-in, padrão desligado).
pub const POLICY_UNIT: &str = "asustuf-policy.service";
pub const POLICY_UNIT_MARKER: &str = "Gerenciado por asustuf-helper policy auto enable";
pub const POLICY_AUTO_STATE_JSON: &str = "/etc/asustuf-policy-auto.json";
pub const POLICY_RUNTIME_STATE_FILE: &str = "/var/lib/asustuf-policy/state.json";
pub const POLICY_LOG_FILE: &str = "/var/log/asustuf-eco/policy.log";

/// Raiz do projeto (contém bin/, gamevisual/, kernel/).
pub fn root_dir() -> PathBuf {
    if let Ok(r) = env::var("ASUSTUF_ROOT") {
        if !r.is_empty() {
            return PathBuf::from(r);
        }
    }
    // Prefere a raiz derivada do próprio executável (instalado em
    // /usr/local/lib/asustuf-armoury ou no checkout de desenvolvimento) para
    // não depender do diretório atual — importante para o helper root via
    // pkexec e para o serviço do modo Otimizado.
    if let Ok(exe) = env::current_exe() {
        for anc in exe.ancestors().skip(1).take(4) {
            if anc.join("bin/asustuf-gamevisual").is_file() {
                return anc.to_path_buf();
            }
        }
    }
    if Path::new("bin/asustuf-gamevisual").is_file() {
        if let Ok(cwd) = env::current_dir() {
            return cwd;
        }
    }
    PathBuf::from("/usr/local/lib/asustuf-armoury")
}

/// Raiz do repositório do driver obrigatório (`asus-tuf-control`).
/// Ordem: ASUSTUF_DRIVER_ROOT, <root>/driver (submódulo git), <root> (layout
/// monorepo), /usr/local/lib/asustuf-control (pacote) e /usr/local/lib/asustuf.
pub fn driver_root(root: &Path) -> PathBuf {
    let looks_like_driver = |p: &Path| {
        p.join("kernel/asustufmux.c").is_file() || p.join("bin/asustuf-mux-switch").is_file()
    };
    if let Ok(r) = env::var("ASUSTUF_DRIVER_ROOT") {
        if !r.is_empty() {
            let p = PathBuf::from(r);
            if looks_like_driver(&p) {
                return p;
            }
        }
    }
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

pub fn now_epoch() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

pub fn read_trim(path: impl AsRef<Path>) -> Option<String> {
    fs::read_to_string(path).ok().map(|s| s.trim().to_string())
}

pub fn read_first_line(path: impl AsRef<Path>) -> Option<String> {
    read_trim(path)
}

pub fn sha256_file(path: impl AsRef<Path>) -> Option<String> {
    let data = fs::read(path).ok()?;
    let mut h = Sha256::new();
    h.update(&data);
    Some(format!("{:x}", h.finalize()))
}

/// Roda um comando e devolve (rc, stdout, stderr); rc=-1 se não executou.
pub fn cmd_output(cmd: &str, args: &[&str]) -> (i32, String, String) {
    match Command::new(cmd).args(args).env("LC_ALL", "C").output() {
        Ok(out) => (
            out.status.code().unwrap_or(-1),
            String::from_utf8_lossy(&out.stdout).to_string(),
            String::from_utf8_lossy(&out.stderr).to_string(),
        ),
        Err(e) => (-1, String::new(), e.to_string()),
    }
}

pub fn cmd_output_env(cmd: &str, args: &[&str], extra_env: &[(&str, &str)]) -> (i32, String, String) {
    let mut c = Command::new(cmd);
    c.args(args).env("LC_ALL", "C");
    for (k, v) in extra_env {
        c.env(k, v);
    }
    match c.output() {
        Ok(out) => (
            out.status.code().unwrap_or(-1),
            String::from_utf8_lossy(&out.stdout).to_string(),
            String::from_utf8_lossy(&out.stderr).to_string(),
        ),
        Err(e) => (-1, String::new(), e.to_string()),
    }
}

/// Roda um comando removendo variáveis de ambiente com os prefixos dados
/// (ex.: fixtures `ASUSTUF_MUX_TEST_*` não devem influenciar gates de root).
pub fn cmd_output_sanitized(
    cmd: &str,
    args: &[&str],
    extra_env: &[(&str, &str)],
    remove_prefixes: &[&str],
) -> (i32, String, String) {
    let mut c = Command::new(cmd);
    c.args(args).env("LC_ALL", "C");
    for (k, v) in extra_env {
        c.env(k, v);
    }
    for (k, _) in env::vars() {
        if remove_prefixes.iter().any(|p| k.starts_with(p)) {
            c.env_remove(k);
        }
    }
    match c.output() {
        Ok(out) => (
            out.status.code().unwrap_or(-1),
            String::from_utf8_lossy(&out.stdout).to_string(),
            String::from_utf8_lossy(&out.stderr).to_string(),
        ),
        Err(e) => (-1, String::new(), e.to_string()),
    }
}

/// Presença real de um executável no PATH (sem executar nada).
pub fn command_exists(name: &str) -> bool {
    if name.contains('/') {
        let p = Path::new(name);
        return p.is_file()
            && fs::metadata(p)
                .map(|m| m.permissions().mode() & 0o111 != 0)
                .unwrap_or(false);
    }
    env::var_os("PATH")
        .map(|paths| {
            env::split_paths(&paths).any(|dir| {
                let p = dir.join(name);
                p.is_file()
                    && fs::metadata(&p)
                        .map(|m| m.permissions().mode() & 0o111 != 0)
                        .unwrap_or(false)
            })
        })
        .unwrap_or(false)
}

/// Verifica a existência de um arquivo de unidade systemd nos diretórios
/// padrão, sem chamar systemctl.
pub fn unit_file_exists(unit: &str) -> bool {
    ["/etc/systemd/system", "/run/systemd/system", "/usr/lib/systemd/system", "/lib/systemd/system"]
        .iter()
        .any(|d| Path::new(d).join(unit).is_file())
}

/// Presença real do atributo sysfs de limite de carga da bateria.
pub fn battery_limit_attr_present() -> bool {
    let base = Path::new("/sys/class/power_supply");
    if let Ok(rd) = fs::read_dir(base) {
        for e in rd.flatten() {
            if e.path().join("charge_control_end_threshold").is_file() {
                return true;
            }
        }
    }
    false
}

pub fn home_of_user(user: &str) -> Option<String> {
    let passwd = fs::read_to_string("/etc/passwd").ok()?;
    for line in passwd.lines() {
        let f: Vec<&str> = line.split(':').collect();
        if f.len() >= 6 && f[0] == user {
            return Some(f[5].to_string());
        }
    }
    None
}

/// Home do usuário da sessão gráfica mesmo quando chamado como root.
pub fn desktop_home() -> PathBuf {
    for key in ["ASUSTUF_HOME", "HOME"] {
        if let Ok(h) = env::var(key) {
            if !h.is_empty() && Path::new(&h).is_dir() {
                if key == "HOME" && env::var("ASUSTUF_HOME").is_ok() {
                    continue;
                }
                return PathBuf::from(h);
            }
        }
    }
    if let Ok(u) = env::var("ASUSTUF_USER") {
        if let Some(h) = home_of_user(&u) {
            return PathBuf::from(h);
        }
    }
    if let Ok(u) = env::var("SUDO_USER") {
        if u != "root" {
            if let Some(h) = home_of_user(&u) {
                return PathBuf::from(h);
            }
        }
    }
    env::var("HOME").map(PathBuf::from).unwrap_or_else(|_| PathBuf::from("/root"))
}

fn card_vendor(card_name: &str) -> Option<String> {
    read_trim(format!("/sys/class/drm/{card_name}/device/vendor"))
}

/// Lista conectores eDP de todos os cards DRM com vendor e status.
pub fn edp_connectors() -> Vec<Value> {
    let mut out = Vec::new();
    let mut cards: Vec<(String, String)> = Vec::new();
    if let Ok(rd) = fs::read_dir("/sys/class/drm") {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if let Some((card, _)) = name.split_once('-') {
                if card.starts_with("card") && !cards.iter().any(|(c, _)| c == card) {
                    if let Some(v) = card_vendor(card) {
                        cards.push((card.to_string(), v));
                    }
                }
            }
        }
    }
    cards.sort();
    for (card, vendor) in cards {
        let prefix = format!("{card}-eDP-");
        if let Ok(rd) = fs::read_dir("/sys/class/drm") {
            let mut names: Vec<String> = rd
                .flatten()
                .map(|e| e.file_name().to_string_lossy().to_string())
                .filter(|n| n.starts_with(&prefix))
                .collect();
            names.sort();
            for n in names {
                let status = read_trim(format!("/sys/class/drm/{n}/status")).unwrap_or_else(|| "unknown".into());
                let edid_bytes = fs::read(format!("/sys/class/drm/{n}/edid")).map(|b| b.len()).unwrap_or(0);
                let gpu = match vendor.as_str() {
                    "0x10de" => "dgpu",
                    "0x8086" | "0x1002" => "igpu",
                    _ => "other",
                };
                out.push(json!({
                    "connector": n,
                    "card": card,
                    "gpu": gpu,
                    "vendor": vendor,
                    "status": status,
                    "connected": status == "connected",
                    "edid_bytes": edid_bytes,
                }));
            }
        }
    }
    out
}

/// "dgpu" se o painel eDP está conectado no card NVIDIA; "igpu" se conectado em Intel/AMD; senão "unknown".
pub fn panel_mux_state() -> &'static str {
    let conns = edp_connectors();
    if conns.iter().any(|c| c["gpu"] == "dgpu" && c["connected"] == true) {
        "dgpu"
    } else if conns.iter().any(|c| c["gpu"] == "igpu" && c["connected"] == true) {
        "igpu"
    } else {
        "unknown"
    }
}

pub fn asus_attrs() -> Value {
    let base = "/sys/class/firmware-attributes/asus-armoury/attributes";
    let mut map = serde_json::Map::new();
    if let Ok(rd) = fs::read_dir(base) {
        let mut names: Vec<String> = rd
            .flatten()
            .map(|e| e.file_name().to_string_lossy().to_string())
            .collect();
        names.sort();
        for n in names {
            if let Some(v) = read_trim(format!("{base}/{n}/current_value")) {
                map.insert(n, Value::String(v));
            }
        }
    }
    Value::Object(map)
}

fn nvidia_pci() -> Option<(String, String)> {
    if let Ok(rd) = fs::read_dir("/sys/class/drm") {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            let Some((card, _)) = name.split_once('-') else { continue };
            if !card.starts_with("card") {
                continue;
            }
            if card_vendor(card).as_deref() == Some("0x10de") {
                let link = fs::canonicalize(format!("/sys/class/drm/{card}/device")).ok()?;
                let pci = link.file_name()?.to_string_lossy().to_string();
                return Some((card.to_string(), pci));
            }
        }
    }
    None
}

pub fn nvidia_power() -> Value {
    let (card, pci) = nvidia_pci().unwrap_or(("card0".into(), "0000:01:00.0".into()));
    let base = format!("/sys/bus/pci/devices/{pci}");
    let proc_power = format!("/proc/driver/nvidia/gpus/{pci}/power");
    let runtime_d3 = read_trim(&proc_power).and_then(|t| {
        t.lines()
            .find(|l| l.starts_with("Runtime D3 status:"))
            .map(|l| l.trim_start_matches("Runtime D3 status:").trim().to_string())
    });
    json!({
        "card": card,
        "pci": pci,
        "power_state": read_trim(format!("{base}/power_state")),
        "runtime_status": read_trim(format!("{base}/power/runtime_status")),
        "runtime_control": read_trim(format!("{base}/power/control")),
        "runtime_d3_status": runtime_d3,
        "driver_version": nvidia_driver_version(),
    })
}

/// Parser puro do conteúdo de /proc/driver/nvidia/version.
/// Ex.: "NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  620.85.02  Release Build  ..."
pub fn parse_nvidia_driver_version(text: &str) -> Option<String> {
    for tok in text.split_whitespace() {
        let parts: Vec<&str> = tok.split('.').collect();
        if parts.len() == 3
            && parts
                .iter()
                .all(|p| !p.is_empty() && p.chars().all(|c| c.is_ascii_digit()))
        {
            return Some(tok.to_string());
        }
    }
    None
}

pub fn nvidia_driver_version() -> Option<String> {
    let text = read_trim("/proc/driver/nvidia/version")?;
    parse_nvidia_driver_version(&text)
}

pub fn module_abi(root: &Path) -> Option<String> {
    let src = fs::read_to_string(driver_root(root).join("kernel/asustufmux.c")).ok()?;
    for line in src.lines() {
        if let Some(rest) = line.strip_prefix("#define ASUSTUFMUX_ABI_VERSION") {
            let q: Vec<&str> = rest.split('"').collect();
            if q.len() >= 2 {
                return Some(q[1].to_string());
            }
        }
    }
    None
}

pub fn module_loaded() -> bool {
    fs::read_to_string("/proc/modules")
        .map(|s| s.lines().any(|l| l.starts_with("asustufmux ")))
        .unwrap_or(false)
}

pub fn kwin_pid() -> Option<u32> {
    if let Ok(rd) = fs::read_dir("/proc") {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if !name.chars().all(|c| c.is_ascii_digit()) {
                continue;
            }
            if let Ok(comm) = fs::read_to_string(e.path().join("comm")) {
                if comm.trim() == "kwin_wayland" {
                    if let Ok(pid) = name.parse::<u32>() {
                        return Some(pid);
                    }
                }
            }
        }
    }
    None
}

pub fn process_running(comm: &str) -> bool {
    if let Ok(rd) = fs::read_dir("/proc") {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if !name.chars().all(|c| c.is_ascii_digit()) {
                continue;
            }
            if let Ok(c) = fs::read_to_string(e.path().join("comm")) {
                if c.trim() == comm {
                    return true;
                }
            }
        }
    }
    false
}

pub fn systemd_active(unit: &str) -> String {
    let (rc, out, _) = cmd_output("systemctl", &["is-active", unit]);
    let s = out.trim().to_string();
    if s.is_empty() {
        format!("inactive(rc={rc})")
    } else {
        s
    }
}

/// Estado bruto de `systemctl is-enabled/is-active` (string vazia nunca: usa
/// `unknown(rc=N)` quando o systemctl não responde).
pub fn systemd_unit_state(verb: &str, unit: &str) -> String {
    let (rc, out, _) = cmd_output("systemctl", &[verb, unit]);
    let s = out.trim().to_string();
    if s.is_empty() {
        format!("unknown(rc={rc})")
    } else {
        s
    }
}

pub fn valid_unit_name(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 128
        && s.ends_with(".service")
        && !s.contains("..")
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '@' | '_' | '.' | '-'))
}

/// Unidade do display manager (plasmalogin.service, sddm.service, ...).
pub fn display_manager_unit() -> String {
    let (_, out, _) = cmd_output("systemctl", &["show", "display-manager.service", "-p", "Id", "--value"]);
    let mut unit = out.trim().to_string();
    if unit.is_empty() || unit == "display-manager.service" {
        if let Ok(tgt) = fs::canonicalize("/etc/systemd/system/display-manager.service") {
            if let Some(name) = tgt.file_name().and_then(|s| s.to_str()) {
                if name.ends_with(".service") {
                    unit = name.to_string();
                }
            }
        }
    }
    if !valid_unit_name(&unit) {
        unit = "plasmalogin.service".to_string();
    }
    unit
}

/// Drop-in do cardwired: sobe antes do display manager, espera udev e limita o start.
pub fn eco_dropin_cardwired(dm_unit: &str) -> String {
    let mut before = String::new();
    if valid_unit_name(dm_unit) && dm_unit != "display-manager.service" {
        before.push_str(dm_unit);
        before.push(' ');
    }
    before.push_str("display-manager.service");
    format!(
        "# {ECO_MARKER} (TUF Control; opt-in persistente)\n\
# Remova com: sudo asustuf-helper eco disable\n\
[Unit]\n\
Before={before}\n\
[Service]\n\
ExecStartPre=-/usr/bin/udevadm settle --timeout=10\n\
TimeoutStartSec=25\n"
    )
}

/// Drop-in do display manager: puxa o cardwired e espera ele iniciar.
pub fn eco_dropin_dm() -> String {
    format!(
        "# {ECO_MARKER} (TUF Control; opt-in persistente)\n\
# Remova com: sudo asustuf-helper eco disable\n\
[Unit]\n\
Wants=cardwired.service\n\
After=cardwired.service\n"
    )
}

/// Unit oneshot do Eco no boot: aplica o perfil de plataforma seguro (Quiet na
/// bateria / Performance na tomada) antes do cardwired/display manager, quando
/// a dGPU ainda está em D0; depois o asusd fica com as trocas automáticas de
/// perfil desligadas para nunca escrever `platform_profile` em D3cold.
pub fn eco_profile_unit_text(root: &Path, helper_exe: &Path) -> String {
    let root_s = root.to_string_lossy();
    let exe_s = helper_exe.to_string_lossy();
    format!(
        "# {ECO_MARKER} (TUF Control; opt-in persistente)\n\
# Remova com: sudo asustuf-helper eco disable\n\
[Unit]\n\
Description=TUF Control — perfil de plataforma no boot (Eco)\n\
ConditionPathExists={ECO_STATE_FILE}\n\
After=local-fs.target\n\
Before=cardwired.service display-manager.service\n\
[Service]\n\
Type=oneshot\n\
ExecStart={exe} --root {root} eco apply-boot-profile\n\
RemainAfterExit=no\n\
[Install]\n\
WantedBy=multi-user.target\n",
        exe = systemd_quote(&exe_s),
        root = systemd_quote(&root_s),
    )
}

fn ron_find_key_token(text: &str, key: &str, from: usize) -> Option<usize> {
    let bytes = text.as_bytes();
    let k = key.as_bytes();
    let mut i = from;
    let mut in_str = false;
    let mut esc = false;
    while i + k.len() <= bytes.len() {
        let c = bytes[i];
        if in_str {
            if esc {
                esc = false;
            } else if c == b'\\' {
                esc = true;
            } else if c == b'"' {
                in_str = false;
            }
            i += 1;
            continue;
        }
        if c == b'"' {
            in_str = true;
            i += 1;
            continue;
        }
        if &bytes[i..i + k.len()] == k {
            let prev_ok = i == 0
                || !(bytes[i - 1].is_ascii_alphanumeric() || bytes[i - 1] == b'_');
            let next = i + k.len();
            let next_ok = next >= bytes.len()
                || !(bytes[next].is_ascii_alphanumeric() || bytes[next] == b'_');
            if prev_ok && next_ok {
                return Some(i);
            }
        }
        i += 1;
    }
    None
}

fn ron_find_matching(text: &str, open_idx: usize, open_ch: u8, close_ch: u8) -> Option<usize> {
    let bytes = text.as_bytes();
    if bytes.get(open_idx).copied() != Some(open_ch) {
        return None;
    }
    let mut depth = 0i32;
    let mut in_str = false;
    let mut esc = false;
    for (i, &c) in bytes.iter().enumerate().skip(open_idx) {
        if in_str {
            if esc {
                esc = false;
            } else if c == b'\\' {
                esc = true;
            } else if c == b'"' {
                in_str = false;
            }
            continue;
        }
        if c == b'"' {
            in_str = true;
        } else if c == open_ch {
            depth += 1;
        } else if c == close_ch {
            depth -= 1;
            if depth == 0 {
                return Some(i);
            }
        }
    }
    None
}

/// Lê o valor booleano de `key: true|false` (fora de strings).
fn ron_get_bool(text: &str, key: &str) -> Option<bool> {
    let kpos = ron_find_key_token(text, key, 0)?;
    let bytes = text.as_bytes();
    let mut i = kpos + key.len();
    while i < bytes.len() && bytes[i].is_ascii_whitespace() {
        i += 1;
    }
    if bytes.get(i) != Some(&b':') {
        return None;
    }
    i += 1;
    while i < bytes.len() && bytes[i].is_ascii_whitespace() {
        i += 1;
    }
    if text[i..].starts_with("true") {
        Some(true)
    } else if text[i..].starts_with("false") {
        Some(false)
    } else {
        None
    }
}

/// Localiza `key: true|false` (fora de strings) e grava o booleano desejado.
/// Retorna (novo_texto, mudou, encontrado).
fn ron_set_bool(text: &str, key: &str, value: bool) -> (String, bool, bool) {
    let want = if value { "true" } else { "false" };
    let Some(kpos) = ron_find_key_token(text, key, 0) else {
        return (text.to_string(), false, false);
    };
    let bytes = text.as_bytes();
    let mut i = kpos + key.len();
    while i < bytes.len() && (bytes[i] == b' ' || bytes[i] == b'\t') {
        i += 1;
    }
    if bytes.get(i) != Some(&b':') {
        return (text.to_string(), false, false);
    }
    i += 1;
    while i < bytes.len() && (bytes[i] == b' ' || bytes[i] == b'\t' || bytes[i] == b'\n' || bytes[i] == b'\r') {
        i += 1;
    }
    let start = i;
    while i < bytes.len() && bytes[i].is_ascii_alphabetic() {
        i += 1;
    }
    let token = &text[start..i];
    if token == want {
        return (text.to_string(), false, true);
    }
    if token != "true" && token != "false" {
        return (text.to_string(), false, false);
    }
    let mut out = String::with_capacity(text.len());
    out.push_str(&text[..start]);
    out.push_str(want);
    out.push_str(&text[i..]);
    (out, true, true)
}

/// Patch opt-in do `/etc/asusd/asusd.ron` para o Eco no boot:
/// - desabilita `change_platform_profile_on_ac` e `..._on_battery` (asusd não
///   escreve `platform_profile` em AC↔bateria — a escrita em D3cold acorda a
///   dGPU por ~22 s, confirmado no teste direcionado);
/// - desabilita `dc_profile_tunings.Quiet.enabled` (evita o write
///   `nv_temp_target=85` em D3cold, que gera `NVRM nvAssert PlatformRequestHandler`).
pub fn patch_asusd_ron_eco(text: &str) -> (String, Value) {
    let mut new = text.to_string();
    let mut actions: Vec<String> = Vec::new();
    let mut errors: Vec<String> = Vec::new();
    let mut warnings: Vec<String> = Vec::new();

    for key in ["change_platform_profile_on_ac", "change_platform_profile_on_battery"] {
        let (n, changed, found) = ron_set_bool(&new, key, false);
        new = n;
        if !found {
            warnings.push(format!("{key} ausente em asusd.ron"));
        } else if changed {
            actions.push(format!("{key}: true → false"));
        }
    }

    if let Some(kpos) = ron_find_key_token(&new, "dc_profile_tunings", 0) {
        let bytes = new.as_bytes();
        let mut i = kpos + "dc_profile_tunings".len();
        while i < bytes.len() && bytes[i].is_ascii_whitespace() {
            i += 1;
        }
        if bytes.get(i) != Some(&b':') {
            errors.push("dc_profile_tunings sem ':'".into());
        } else {
            i += 1;
            while i < bytes.len() && bytes[i].is_ascii_whitespace() {
                i += 1;
            }
            if bytes.get(i) != Some(&b'{') {
                errors.push("dc_profile_tunings sem '{'".into());
            } else if let Some(cb) = ron_find_matching(&new, i, b'{', b'}') {
                let block = &new[i..=cb];
                if let Some(qpos) = ron_find_key_token(block, "Quiet", 0) {
                    let bb = block.as_bytes();
                    let mut j = qpos + "Quiet".len();
                    while j < bb.len() && bb[j].is_ascii_whitespace() {
                        j += 1;
                    }
                    if bb.get(j) != Some(&b':') {
                        errors.push("dc_profile_tunings.Quiet sem ':'".into());
                    } else {
                        j += 1;
                        while j < bb.len() && bb[j].is_ascii_whitespace() {
                            j += 1;
                        }
                        if bb.get(j) != Some(&b'(') {
                            errors.push("dc_profile_tunings.Quiet sem '('".into());
                        } else if let Some(cp) = ron_find_matching(block, j, b'(', b')') {
                            let tup = &block[j..=cp];
                            let (new_tup, changed, found) = ron_set_bool(tup, "enabled", false);
                            if !found {
                                errors.push("dc_profile_tunings.Quiet.enabled não encontrado".into());
                            } else if changed {
                                let new_block = format!("{}{}{}", &block[..j], new_tup, &block[cp + 1..]);
                                let updated = format!("{}{}{}", &new[..i], new_block, &new[cb + 1..]);
                                new = updated;
                                actions.push("dc_profile_tunings.Quiet.enabled: true → false".into());
                            }
                        } else {
                            errors.push("dc_profile_tunings.Quiet sem ')' correspondente".into());
                        }
                    }
                } else {
                    errors.push("dc_profile_tunings.Quiet não encontrado".into());
                }
            } else {
                errors.push("dc_profile_tunings sem '}' correspondente".into());
            }
        }
    } else {
        errors.push("dc_profile_tunings não encontrado".into());
    }

    let info = json!({
        "changed": new != text,
        "actions": actions,
        "warnings": warnings,
        "errors": errors,
    });
    (new, info)
}

pub fn parse_mode_json(text: &str) -> Option<String> {
    let v: Value = serde_json::from_str(text).ok()?;
    v.get("mode").and_then(|m| m.as_str()).map(|s| s.to_string())
}

/// Lê uma config do cardwire via CLI; normaliza "true"/"false" quando possível.
pub fn cardwire_config_value(key: &str) -> Result<String, String> {
    let (rc, out, err) = cmd_output("cardwire", &["config", key]);
    if rc != 0 {
        return Err(format!("cardwire config {key} rc={rc}: {}{}", out.trim(), err.trim()));
    }
    let raw = out.trim().to_string();
    let low = raw.to_ascii_lowercase();
    if low.ends_with("true") {
        Ok("true".to_string())
    } else if low.ends_with("false") {
        Ok("false".to_string())
    } else {
        Ok(raw)
    }
}

pub fn cardwire_get_mode() -> Option<String> {
    let (rc, out, _) = cmd_output("cardwire", &["get"]);
    if rc != 0 {
        return None;
    }
    out.lines()
        .find(|l| l.starts_with("Current Mode:"))
        .map(|l| l.trim_start_matches("Current Mode:").trim().to_string())
}

fn tail_lines(path: &str, n: usize) -> Vec<String> {
    match fs::read_to_string(path) {
        Ok(s) => {
            let lines: Vec<&str> = s.lines().collect();
            lines[lines.len().saturating_sub(n)..]
                .iter()
                .map(|l| l.to_string())
                .collect()
        }
        Err(_) => Vec::new(),
    }
}

pub fn ac_online() -> bool {
    if let Ok(rd) = fs::read_dir("/sys/class/power_supply") {
        for e in rd.flatten() {
            let ty = read_trim(e.path().join("type")).unwrap_or_default();
            if ty == "Mains" && read_trim(e.path().join("online")).as_deref() == Some("1") {
                return true;
            }
        }
    }
    false
}

/// Status somente leitura do Eco no boot persistente (funciona sem root).
pub fn eco_status(_root: &Path) -> Value {
    let state_path = Path::new(ECO_STATE_FILE);
    let state_json = fs::read_to_string(state_path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok());
    let state_present = state_json.is_some();
    let state_enabled = state_json
        .as_ref()
        .and_then(|s| s.get("enabled"))
        .and_then(|v| v.as_bool())
        .unwrap_or(false);
    let state_dm = state_json
        .as_ref()
        .and_then(|s| s.get("dm_unit"))
        .and_then(|v| v.as_str())
        .filter(|s| valid_unit_name(s))
        .map(|s| s.to_string());
    let dm_unit = state_dm.unwrap_or_else(display_manager_unit);

    let cw_path = PathBuf::from("/etc/systemd/system/cardwired.service.d").join(ECO_DROPIN_NAME);
    let dm_path = PathBuf::from("/etc/systemd/system")
        .join(format!("{dm_unit}.d"))
        .join(ECO_DROPIN_NAME);
    let dropin_info = |p: &Path| -> Value {
        let text = fs::read_to_string(p).ok();
        let present = p.is_file();
        let managed = text.as_deref().map(|t| t.contains(ECO_MARKER)).unwrap_or(false);
        json!({
            "path": p.to_string_lossy(),
            "present": present,
            "managed": managed,
            "bytes": text.as_ref().map(|t| t.len()).unwrap_or(0),
        })
    };
    let cw_drop = dropin_info(&cw_path);
    let dm_drop = dropin_info(&dm_path);
    let dropins_present = cw_drop["present"] == true && dm_drop["present"] == true;

    let cardwired_enabled_raw = systemd_unit_state("is-enabled", "cardwired.service");
    let cardwired_active_raw = systemd_unit_state("is-active", "cardwired.service");
    let cardwired_enabled_bool = cardwired_enabled_raw.starts_with("enabled");
    let cardwired_active_bool = cardwired_active_raw == "active";

    let mode_json_text = fs::read_to_string(CARDWIRE_MODE_JSON).ok();
    let mode_json_mode = mode_json_text.as_deref().and_then(parse_mode_json);
    let mode_json_meta = fs::metadata(CARDWIRE_MODE_JSON).ok();
    let live_mode = mode_json_mode.clone().or_else(cardwire_get_mode);

    let cfg_nv = cardwire_config_value("experimental-nvidia-block");
    let cfg_bat = cardwire_config_value("battery-auto-switch");
    let cfg_ok = match (&cfg_nv, &cfg_bat) {
        (Ok(a), Ok(b)) => Some(a == "true" && b == "false"),
        _ => None,
    };
    let cfg_error = match (&cfg_nv, &cfg_bat) {
        (Err(e), _) => Some(e.clone()),
        (_, Err(e)) => Some(e.clone()),
        _ => None,
    };

    let state_applied = state_json
        .as_ref()
        .and_then(|s| s.get("applied"))
        .cloned()
        .unwrap_or(Value::Null);
    let state_mode_integrated = state_applied
        .get("mode")
        .and_then(|v| v.as_str())
        .map(|m| m.eq_ignore_ascii_case("integrated"))
        .unwrap_or(false);
    let live_integrated = live_mode
        .as_deref()
        .map(|m| m.eq_ignore_ascii_case("integrated"))
        .unwrap_or(false);
    let mode_ok = live_integrated || (live_mode.is_none() && state_mode_integrated);
    let configs_ok = cfg_ok != Some(false);
    let ron_text = fs::read_to_string(ASUSD_RON_PATH).ok();
    let ron_quiet_dc_disabled = ron_text
        .as_deref()
        .and_then(|t| {
            let kpos = ron_find_key_token(t, "dc_profile_tunings", 0)?;
            let open = t[kpos..].find('{')? + kpos;
            let close = ron_find_matching(t, open, b'{', b'}')?;
            let block = &t[open..=close];
            let qpos = ron_find_key_token(block, "Quiet", 0)?;
            let popen = block[qpos..].find('(')? + qpos;
            let pclose = ron_find_matching(block, popen, b'(', b')')?;
            ron_get_bool(&block[popen..=pclose], "enabled")
        })
        .map(|enabled| !enabled)
        .unwrap_or(false);
    let ron_auto_profile_off = ron_text
        .as_deref()
        .map(|t| {
            ron_get_bool(t, "change_platform_profile_on_ac") == Some(false)
                && ron_get_bool(t, "change_platform_profile_on_battery") == Some(false)
        })
        .unwrap_or(false);
    let profile_unit_text = fs::read_to_string(ECO_PROFILE_COMPAT_PATH).ok();
    let profile_unit_managed = profile_unit_text
        .as_deref()
        .map(|t| t.contains(ECO_MARKER))
        .unwrap_or(false);
    let guard_ok = if ron_text.is_some() {
        ron_quiet_dc_disabled && ron_auto_profile_off && profile_unit_managed
    } else {
        profile_unit_managed
    };
    let fully_applied =
        state_enabled && dropins_present && cardwired_enabled_bool && mode_ok && configs_ok && guard_ok;

    json!({
        "ok": true,
        "enabled": state_enabled,
        "fully_applied": fully_applied,
        "state_file": ECO_STATE_FILE,
        "state_present": state_present,
        "state": state_json,
        "state_applied": state_applied,
        "dm_unit": dm_unit,
        "panel_mux": panel_mux_state(),
        "dropins": {
            "cardwired": cw_drop,
            "display_manager": dm_drop,
            "all_present": dropins_present,
        },
        "cardwired": {
            "enabled": cardwired_enabled_bool,
            "enabled_state": cardwired_enabled_raw,
            "active": cardwired_active_bool,
            "active_state": cardwired_active_raw,
        },
        "mode_json": {
            "path": CARDWIRE_MODE_JSON,
            "exists": mode_json_meta.is_some(),
            "readable": mode_json_text.is_some(),
            "mode": mode_json_mode,
        },
        "mode": live_mode,
        "configs": {
            "experimental_nvidia_block": cfg_nv.as_ref().ok(),
            "battery_auto_switch": cfg_bat.as_ref().ok(),
            "expected": {
                "experimental_nvidia_block": "true",
                "battery_auto_switch": "false",
            },
            "ok": cfg_ok,
            "error": cfg_error,
        },
        "asusd_guard": {
            "ron_exists": ron_text.is_some(),
            "quiet_dc_tuning_disabled": ron_quiet_dc_disabled,
            "auto_platform_profile_off": ron_auto_profile_off,
            "boot_profile_unit_managed": profile_unit_managed,
            "boot_profile_unit": ECO_PROFILE_COMPAT_PATH,
            "ok": guard_ok,
        },
        "log_file": ECO_LOG_FILE,
    })
}

fn systemd_quote(s: &str) -> String {
    if s.chars().any(|c| c.is_whitespace() || c == '"' || c == '\\') {
        format!("\"{}\"", s.replace('\\', "\\\\").replace('"', "\\\""))
    } else {
        s.to_string()
    }
}

/// Conteúdo da unit de sistema instalada por `policy auto enable` (opt-in).
pub fn policy_unit_text(root: &Path) -> String {
    let root_s = root.to_string_lossy();
    let script_s = root.join("bin/asustuf-policy-daemon").to_string_lossy().to_string();
    let doc_s = root.join("docs/software.md").to_string_lossy().to_string();
    format!(
        "# {POLICY_UNIT_MARKER} (TUF Control; opt-in — desligado por padrão)\n\
# Desative com: sudo asustuf-helper policy auto disable\n\
[Unit]\n\
Description=TUF Control — modo Otimizado / política automática AC↔bateria (opt-in)\n\
Documentation=file://{doc}\n\
After=multi-user.target asusd.service cardwired.service\n\
[Service]\n\
Type=simple\n\
WorkingDirectory={wd}\n\
ExecStart={exec}\n\
Restart=on-failure\n\
RestartSec=5\n\
Environment=ASUSTUF_ROOT={envroot}\n\
Nice=10\n\
[Install]\n\
WantedBy=multi-user.target\n",
        doc = doc_s,
        wd = systemd_quote(&root_s),
        exec = format!(
            "{} --root {}",
            systemd_quote(&script_s),
            systemd_quote(&root_s)
        ),
        envroot = systemd_quote(&root_s),
    )
}

/// Status somente leitura da política automática AC↔bateria (opt-in).
pub fn policy_auto_status(root: &Path) -> Value {
    let enabled_raw = systemd_unit_state("is-enabled", POLICY_UNIT);
    let active_raw = systemd_unit_state("is-active", POLICY_UNIT);
    let mut unit_paths = Vec::new();
    for p in [
        PathBuf::from("/etc/systemd/system").join(POLICY_UNIT),
        PathBuf::from("/usr/lib/systemd/system").join(POLICY_UNIT),
        PathBuf::from("/usr/local/lib/asustuf-armoury/systemd").join(POLICY_UNIT),
    ] {
        if p.is_file() {
            unit_paths.push(p.to_string_lossy().to_string());
        }
    }
    let (_, load_out, _) = cmd_output("systemctl", &["show", POLICY_UNIT, "-p", "LoadState", "--value"]);
    let load_state = load_out.trim().to_string();
    let state = fs::read_to_string(POLICY_RUNTIME_STATE_FILE)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok());
    let log_tail = tail_lines(POLICY_LOG_FILE, 6);
    let template_present = root.join("systemd").join(POLICY_UNIT).is_file();
    let enabled_bool = enabled_raw.starts_with("enabled");
    let active_bool = active_raw == "active";
    json!({
        "ok": true,
        "unit": POLICY_UNIT,
        "enabled": enabled_bool,
        "enabled_state": enabled_raw,
        "active": active_bool,
        "active_state": active_raw,
        "installed": !unit_paths.is_empty() || load_state == "loaded",
        "load_state": load_state,
        "unit_files": unit_paths,
        "template_present": template_present,
        "state_file": POLICY_RUNTIME_STATE_FILE,
        "state_json": POLICY_AUTO_STATE_JSON,
        "last_state": state,
        "log_file": POLICY_LOG_FILE,
        "log_tail": log_tail,
        "default_enabled": false,
        "note": "Política automática AC↔bateria é opt-in (padrão desligado); desative antes de rodar eco-boot/battery-test/night-lab.",
    })
}

pub fn wake_checks(read_running_dsdt: bool) -> Value {
    let override_sha = sha256_file(DSDT_OVERRIDE_PATH);
    let override_ok = override_sha.as_deref() == Some(EXPECTED_DSDT_SHA256);
    let (running_sha, running_matches, running_error) = if read_running_dsdt {
        match sha256_file("/sys/firmware/acpi/tables/DSDT") {
            Some(h) => {
                let m = h == EXPECTED_DSDT_SHA256;
                (Some(h), Some(m), None)
            }
            None => (None, None, Some("sem permissao para ler /sys/firmware/acpi/tables/DSDT".to_string())),
        }
    } else {
        (None, None, None)
    };

    let hook_ok = fs::read_to_string("/etc/mkinitcpio.conf")
        .map(|s| {
            s.lines().any(|l| {
                let t = l.trim();
                !t.starts_with('#') && t.starts_with("HOOKS=") && t.contains("acpi_override")
            })
        })
        .unwrap_or(false);

    let mem_sleep_raw = read_trim("/sys/power/mem_sleep").unwrap_or_default();
    let s2idle = mem_sleep_raw.contains("[s2idle]");

    let wakeup_raw = read_trim("/proc/acpi/wakeup").unwrap_or_default();
    let lid0_lines: Vec<&str> = wakeup_raw
        .lines()
        .filter(|l| l.split_whitespace().next() == Some("LID0"))
        .collect();
    let lid0_enabled = lid0_lines.iter().any(|l| l.contains("*enabled"));
    let lid0_line = lid0_lines.first().map(|s| s.trim().to_string());

    // Touchpad I2C: ASUP1205 e ITE5570 (mesmos dispositivos do laudo de wake).
    let mut touchpad_sources: Vec<String> = Vec::new();
    if let Ok(rd) = fs::read_dir("/sys/bus/i2c/devices") {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if name.contains("ASUP1205") || name.contains("ITE5570") {
                let p = e.path().join("power/wakeup");
                if let Some(v) = read_trim(&p) {
                    touchpad_sources.push(format!("{name}={v}"));
                }
            }
        }
    }
    touchpad_sources.sort();
    let touchpad_wakeup = touchpad_sources.iter().any(|s| s.ends_with("=enabled"));

    let rtc_wakeup = read_trim("/sys/class/rtc/rtc0/device/power/wakeup").as_deref() == Some("enabled");
    let resume = read_trim("/sys/power/resume").unwrap_or_default();
    let cmdline = read_trim("/proc/cmdline").unwrap_or_default();
    let hibernate_configured = !resume.is_empty() && resume != "0:0" && cmdline.contains("resume=");

    let checks = json!({
        "override_file_hash_ok": override_ok,
        "acpi_override_hook": hook_ok,
        "s2idle_selected": s2idle,
        "lid0_wakeup_enabled": lid0_enabled,
        "touchpad_wakeup_enabled": touchpad_wakeup,
        "rtc_wakeup_enabled": rtc_wakeup,
    });
    let mut ok = override_ok && hook_ok && s2idle && lid0_enabled && touchpad_wakeup && rtc_wakeup;
    if let Some(m) = running_matches {
        ok = ok && m;
    }
    json!({
        "ok": ok,
        "checks": checks,
        "override_sha256": override_sha,
        "expected_sha256": EXPECTED_DSDT_SHA256,
        "running_dsdt_sha256": running_sha,
        "running_dsdt_matches_override": running_matches,
        "running_dsdt_error": running_error,
        "mem_sleep": mem_sleep_raw,
        "lid0_line": lid0_line,
        "touchpad_sources": touchpad_sources,
        "rtc_wakeup": rtc_wakeup,
        "hibernate_configured": hibernate_configured,
        "resume": resume,
    })
}

pub fn cardwire_state() -> Value {
    let svc = systemd_active("cardwired");
    let nv_power = nvidia_power();
    if svc != "active" {
        // Sem daemon, `cardwire` CLI responde "Cannot communicate with cardwired";
        // isso é estado normal quando o serviço está parado (opt-in), não erro.
        return json!({
            "available": false,
            "service": svc,
            "service_active": false,
            "mode": Value::Null,
            "mode_lower": Value::Null,
            "available_modes": Value::Null,
            "gpus": Value::Null,
            "dgpu_id": Value::Null,
            "dgpu_blocked": Value::Null,
            "dgpu_power": Value::Null,
            "dgpu_lsof": Value::Null,
            "nvidia_power": nv_power,
            "nvidia_block_config": Value::Null,
            "battery_auto_switch": Value::Null,
            "error": Value::Null,
            "reason": "cardwired parado; o helper inicia o serviço ao aplicar um modo",
            "synced": true,
        });
    }
    let (rc, out, _err) = cmd_output("cardwire", &["get"]);
    if rc != 0 {
        return json!({
            "available": false,
            "service": svc,
            "service_active": true,
            "mode": Value::Null,
            "mode_lower": Value::Null,
            "nvidia_power": nv_power,
            "error": "cardwired ativo, mas o CLI cardwire não respondeu",
            "reason": "timeout/falha de comunicação com o daemon cardwired",
            "synced": false,
        });
    }
    let mode = out
        .lines()
        .find(|l| l.starts_with("Current Mode:"))
        .map(|l| l.trim_start_matches("Current Mode:").trim().to_string());
    let available = out
        .lines()
        .find(|l| l.starts_with("Available Mode:"))
        .map(|l| l.trim_start_matches("Available Mode:").trim().to_string());
    let (lrc, lout, _lerr) = cmd_output("cardwire", &["list", "--json"]);
    let gpus: Value = if lrc == 0 {
        serde_json::from_str::<Value>(&lout).unwrap_or(Value::Null)
    } else {
        Value::Null
    };
    let mut dgpu_id: Option<String> = None;
    let mut dgpu_blocked: Option<bool> = None;
    if let Some(obj) = gpus.as_object() {
        for (k, g) in obj {
            let is_dgpu = g.get("discrete").and_then(|b| b.as_bool()) == Some(true)
                || g.get("device_type").and_then(|s| s.as_str()) == Some("Discrete")
                || g.get("pci").and_then(|s| s.as_str()).map(|s| s.contains("01:00.0")).unwrap_or(false)
                || g.get("vendor").and_then(|s| s.as_str()).map(|s| s.to_ascii_lowercase().contains("nvidia")).unwrap_or(false);
            if is_dgpu {
                let id = g.get("id").map(|v| v.to_string().trim_matches('"').to_string())
                    .unwrap_or_else(|| k.clone());
                dgpu_id = Some(id);
                dgpu_blocked = g.get("blocked").and_then(|b| b.as_bool());
                break;
            }
        }
    }
    let mut dgpu_power: Option<String> = None;
    let mut dgpu_lsof: Option<Value> = None;
    if let Some(id) = dgpu_id.as_deref() {
        let (prc, pout, _) = cmd_output("cardwire", &["gpu", id, "--power"]);
        if prc == 0 {
            dgpu_power = pout.lines().rev().find(|l| !l.trim().is_empty()).map(|s| s.trim().to_string());
        }
        let (frc, fout, _) = cmd_output("cardwire", &["gpu", id, "--lsof"]);
        if frc == 0 {
            let mut map = serde_json::Map::new();
            let mut holders: Vec<String> = Vec::new();
            for line in fout.lines() {
                let Some((path, rest)) = line.trim().split_once(':') else { continue };
                if !path.starts_with('/') { continue; }
                let names: Vec<String> = rest
                    .trim()
                    .trim_start_matches('[')
                    .trim_end_matches(']')
                    .split(',')
                    .map(|s| s.trim().trim_matches('"').to_string())
                    .filter(|s| !s.is_empty())
                    .collect();
                for n in &names {
                    if !holders.contains(n) { holders.push(n.clone()); }
                }
                map.insert(path.to_string(), json!(names));
            }
            dgpu_lsof = Some(json!({"map": map, "holders": holders}));
        }
    }
    let nvidia_block_config = cmd_output("cardwire", &["config", "experimental-nvidia-block"]).1.trim().to_string();
    let battery_auto_switch = cmd_output("cardwire", &["config", "battery-auto-switch"]).1.trim().to_string();
    json!({
        "available": true,
        "service": svc,
        "service_active": true,
        "mode": mode,
        "mode_lower": mode.as_ref().map(|m| m.to_ascii_lowercase()),
        "available_modes": available,
        "gpus": gpus,
        "dgpu_id": dgpu_id,
        "dgpu_blocked": dgpu_blocked,
        "dgpu_power": dgpu_power,
        "dgpu_lsof": dgpu_lsof,
        "nvidia_power": nv_power,
        "nvidia_block_config": nvidia_block_config,
        "battery_auto_switch": battery_auto_switch,
        "error": Value::Null,
        "synced": true,
    })
}

/// Estado do asusctl/asusd/PPD/EPP/curvas para sincronizar com a UI e o status.
pub fn canonical_profile() -> String {
    let p = read_trim("/sys/firmware/acpi/platform_profile").unwrap_or_default().to_ascii_lowercase();
    match p.as_str() {
        "quiet" => "Quiet".to_string(),
        "performance" => "Performance".to_string(),
        _ => "Balanced".to_string(),
    }
}

fn parse_int_list(s: &str) -> Vec<i64> {
    let start = s.find('(').map(|i| i + 1).unwrap_or(0);
    let end = s.rfind(')').unwrap_or(s.len());
    if start >= end || end > s.len() {
        return Vec::new();
    }
    let inner = &s[start..end];
    inner
        .split(',')
        .filter_map(|x| x.trim().parse::<i64>().ok())
        .collect()
}

pub fn parse_fan_curves_output(out: &str) -> Value {
    let mut curves = serde_json::Map::new();
    let mut fan = String::new();
    let mut pwm: Vec<i64> = Vec::new();
    let mut temp: Vec<i64> = Vec::new();
    let mut enabled = false;
    let mut have = false;
    let flush = |curves: &mut serde_json::Map<String, Value>, fan: &str, pwm: &[i64], temp: &[i64], enabled: bool| {
        if fan.is_empty() || (pwm.is_empty() && temp.is_empty()) { return; }
        let key = fan.to_ascii_lowercase();
        curves.insert(key, json!({
            "fan": fan,
            "pwm": pwm,
            "temp": temp,
            "enabled": enabled,
        }));
    };
    for line in out.lines() {
        let t = line.trim();
        if t.starts_with("fan:") {
            fan = t.trim_start_matches("fan:").trim().trim_end_matches(',').trim().to_string();
            pwm.clear();
            temp.clear();
            enabled = false;
            have = true;
        } else if t.starts_with("pwm:") {
            pwm = parse_int_list(t.trim_start_matches("pwm:"));
        } else if t.starts_with("temp:") {
            temp = parse_int_list(t.trim_start_matches("temp:"));
        } else if t.starts_with("enabled:") {
            enabled = t.trim_start_matches("enabled:").trim().trim_end_matches(',').trim() == "true";
        } else if (t == ")" || t == "),") && have {
            flush(&mut curves, &fan, &pwm, &temp, enabled);
            fan.clear();
            pwm.clear();
            temp.clear();
            have = false;
        }
    }
    Value::Object(curves)
}

pub fn fan_curves_for_profile(profile: &str) -> Value {
    if !["Quiet", "Balanced", "Performance"].contains(&profile) {
        return json!({"ok": false, "error": format!("perfil invalido: {profile}")});
    }
    let (rc, out, err) = cmd_output("asusctl", &["fan-curve", "--mod-profile", profile]);
    let curves = parse_fan_curves_output(&out);
    json!({
        "ok": rc == 0 && curves.get("cpu").is_some() && curves.get("gpu").is_some(),
        "profile": profile,
        "curves": curves,
        "stdout": out.trim(),
        "stderr": err.trim(),
    })
}

pub fn nvidia_telemetry() -> Value {
    let power = nvidia_power();
    let state = power.get("power_state").and_then(|v| v.as_str()).unwrap_or("");
    let runtime = power.get("runtime_status").and_then(|v| v.as_str()).unwrap_or("");
    if state.eq_ignore_ascii_case("d3cold") || runtime.eq_ignore_ascii_case("suspended") {
        return json!({"ok": false, "available": false, "reason": "dGPU em economia/suspensa; leitura não consultada para não acordá-la"});
    }
    let (rc, out, err) = cmd_output(
        "timeout",
        &["2", "nvidia-smi", "--query-gpu=temperature.gpu,utilization.gpu,memory.used,memory.total,power.draw,clocks.sm,clocks.mem", "--format=csv,noheader,nounits"],
    );
    if rc != 0 {
        return json!({"ok": false, "available": false, "error": format!("nvidia-smi rc={rc}: {}", err.trim())});
    }
    let line = out.lines().find(|l| !l.trim().is_empty()).unwrap_or("").trim();
    let f: Vec<&str> = line.split(',').map(|x| x.trim()).collect();
    let num = |i: usize| -> Value {
        f.get(i).and_then(|s| s.parse::<f64>().ok()).map(|v| json!((v * 10.0).round() / 10.0)).unwrap_or(Value::Null)
    };
    json!({
        "ok": f.len() >= 5 && f[0].parse::<f64>().is_ok(),
        "available": f.len() >= 5 && f[0].parse::<f64>().is_ok(),
        "temperature_c": num(0),
        "utilization_pct": num(1),
        "memory_used_mb": num(2),
        "memory_total_mb": num(3),
        "power_w": num(4),
        "sm_clock_mhz": num(5),
        "memory_clock_mhz": num(6),
        "nvidia_power_state": state,
        "nvidia_runtime_status": runtime,
    })
}

pub fn asusctl_state() -> Value {
    let (rc, out, err) = cmd_output("asusctl", &["profile", "get"]);
    let mut active_profile = String::new();
    let mut ac_profile = String::new();
    let mut battery_profile = String::new();
    if rc == 0 {
        for line in out.lines() {
            let t = line.trim();
            if let Some(v) = t.strip_prefix("Active profile:") {
                active_profile = v.trim().to_string();
            } else if let Some(v) = t.strip_prefix("AC profile") {
                ac_profile = v.trim().to_string();
            } else if let Some(v) = t.strip_prefix("Battery profile") {
                battery_profile = v.trim().to_string();
            }
        }
    }
    let epp = read_trim("/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference").unwrap_or_default();
    let epp_avail = read_trim("/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_available_preferences").unwrap_or_default();
    let (frc, fout, ferr) = cmd_output("asusctl", &["fan-curve", "--get-enabled"]);
    let fan_lines: Vec<String> = fout.lines().map(|l| l.trim().to_string()).filter(|l| !l.is_empty()).collect();
    let fan_curves_enabled = asusctl::parse_fan_curve_enabled_output(&fout);
    let (plrc, plout, _) = cmd_output("asusctl", &["profile", "list"]);
    let profiles_available = if plrc == 0 {
        json!(asusctl::parse_profile_list_output(&plout))
    } else {
        json!([])
    };
    let fan_curves_file_path = "/etc/asusd/fan_curves.ron";
    let fan_curves_file = match fs::read_to_string(fan_curves_file_path) {
        Ok(text) => json!({
            "ok": true,
            "path": fan_curves_file_path,
            "profiles": asusctl::parse_fan_curves_ron(&text),
        }),
        Err(e) => json!({
            "ok": false,
            "path": fan_curves_file_path,
            "profiles": {},
            "error": e.to_string(),
        }),
    };
    let ron = fs::read_to_string("/etc/asusd/asusd.ron").unwrap_or_default();
    let tunings = asusctl::parse_asusd_ron_tunings(&ron);
    let ron_flag = |key: &str| -> Option<bool> {
        for line in ron.lines() {
            let t = line.trim();
            if let Some(rest) = t.strip_prefix(key) {
                let rest = rest.trim_start_matches(|c: char| c == ':' || c.is_whitespace());
                if rest.starts_with("true") { return Some(true); }
                if rest.starts_with("false") { return Some(false); }
            }
        }
        None
    };
    let platform_profile = read_trim("/sys/firmware/acpi/platform_profile");
    let choices = read_trim("/sys/firmware/acpi/platform_profile_choices");
    json!({
        "ok": rc == 0,
        "active_profile": if active_profile.is_empty() { Value::Null } else { json!(active_profile) },
        "ac_profile": if ac_profile.is_empty() { Value::Null } else { json!(ac_profile) },
        "battery_profile": if battery_profile.is_empty() { Value::Null } else { json!(battery_profile) },
        "platform_profile": platform_profile,
        "platform_profile_choices": choices,
        "epp": epp,
        "epp_available": epp_avail,
        "ppd_profile": ppd_get(),
        "asusd": systemd_active("asusd"),
        "profiles_available": profiles_available,
        "fan_curves": {
            "ok": frc == 0,
            "lines": fan_lines,
            "enabled": fan_curves_enabled,
            "error": if frc == 0 { String::new() } else { ferr.trim().to_string() },
        },
        "fan_curves_file": fan_curves_file,
        "fan_curves_profile": fan_curves_for_profile(&canonical_profile()),
        "asusd_ron": {
            "linked_epp": ron_flag("platform_profile_linked_epp"),
            "change_on_battery": ron_flag("change_platform_profile_on_battery"),
            "change_on_ac": ron_flag("change_platform_profile_on_ac"),
            "profile_on_battery": ron.lines().find_map(|l| l.trim().strip_prefix("platform_profile_on_battery:")).map(|s| s.trim().trim_end_matches(',').to_string()),
            "profile_on_ac": ron.lines().find_map(|l| l.trim().strip_prefix("platform_profile_on_ac:")).map(|s| s.trim().trim_end_matches(',').to_string()),
            "tunings": tunings,
        },
        "raw": out.trim(),
        "error": if rc == 0 { String::new() } else { err.trim().to_string() },
        "synced": rc == 0,
    })
}

pub fn cpu_cores_state(root: &Path) -> Value {
    let script = root.join("bin/asustuf-cpu-cores");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["status"]);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                v["stderr"] = Value::String(err.trim().to_string());
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out.trim(), "stderr": err.trim()}),
    }
}

pub fn display_mode_state(root: &Path) -> Value {
    let script = root.join("bin/asustuf-display-mode");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["status"]);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                v["stderr"] = Value::String(err.trim().to_string());
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out.trim(), "stderr": err.trim()}),
    }
}

pub fn display_set_refresh(root: &Path, target: &str) -> Value {
    if target != "60" && target != "max" {
        return json!({"ok": false, "error": format!("alvo de taxa de atualizacao invalido: {target}")});
    }
    let script = root.join("bin/asustuf-display-mode");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["set", "--refresh", target]);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                v["stderr"] = Value::String(err.trim().to_string());
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out.trim(), "stderr": err.trim()}),
    }
}

pub fn control_settings_path() -> PathBuf {
    PathBuf::from("/var/lib/asustuf/settings.json")
}

pub fn read_control_settings() -> Value {
    fs::read_to_string(control_settings_path())
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or_else(|| json!({}))
}

/// Caminho do config de jogos adicionados pelo usuário na aba Jogos.
pub fn games_config_path() -> PathBuf {
    if let Ok(p) = env::var("ASUSTUF_GAMES_CONFIG") {
        if !p.trim().is_empty() {
            return PathBuf::from(p.trim());
        }
    }
    desktop_home().join(".config/asustuf/armoury/games.json")
}

fn base64_encode(data: &[u8]) -> String {
    const TABLE: &[u8; 64] =
        b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(data.len().div_ceil(3) * 4);
    for chunk in data.chunks(3) {
        let b0 = chunk[0] as u32;
        let b1 = *chunk.get(1).unwrap_or(&0) as u32;
        let b2 = *chunk.get(2).unwrap_or(&0) as u32;
        let n = (b0 << 16) | (b1 << 8) | b2;
        out.push(TABLE[((n >> 18) & 63) as usize] as char);
        out.push(TABLE[((n >> 12) & 63) as usize] as char);
        if chunk.len() > 1 {
            out.push(TABLE[((n >> 6) & 63) as usize] as char);
        } else {
            out.push('=');
        }
        if chunk.len() > 2 {
            out.push(TABLE[(n & 63) as usize] as char);
        } else {
            out.push('=');
        }
    }
    out
}

fn icon_mime(path: &str) -> &'static str {
    match Path::new(path)
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_ascii_lowercase()
        .as_str()
    {
        "jpg" | "jpeg" => "image/jpeg",
        "png" => "image/png",
        "webp" => "image/webp",
        "svg" => "image/svg+xml",
        "gif" => "image/gif",
        "xpm" => "image/x-xpixmap",
        _ => "image/png",
    }
}

/// Embute o ícone local do jogo como data URI para atravessar o sandbox do
/// Flatpak (a UI no sandbox não lê caminhos do host, mas o daemon sim).
/// Mantém `icon_path` com o caminho original para persistir na lista adicionada.
fn game_with_icon_data(obj: &serde_json::Map<String, Value>) -> Value {
    let mut out = obj.clone();
    let icon = obj
        .get("icon")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .trim()
        .to_string();
    let icon_path = obj
        .get("icon_path")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .trim()
        .to_string();
    if icon.starts_with("data:") {
        return Value::Object(out);
    }
    let path = if !icon_path.is_empty() { icon_path } else { icon };
    if path.is_empty() {
        return Value::Object(out);
    }
    let p = Path::new(&path);
    if let Ok(meta) = fs::metadata(p) {
        if meta.is_file() && meta.len() <= 4 * 1024 * 1024 {
            if let Ok(bytes) = fs::read(p) {
                out.insert(
                    "icon".into(),
                    Value::String(format!(
                        "data:{};base64,{}",
                        icon_mime(&path),
                        base64_encode(&bytes)
                    )),
                );
                out.insert("icon_path".into(), Value::String(path));
            }
        }
    }
    Value::Object(out)
}

fn embed_games_icons(v: &mut Value) {
    if let Some(games) = v.get_mut("games").and_then(|g| g.as_array_mut()) {
        for g in games.iter_mut() {
            if let Some(obj) = g.as_object() {
                *g = game_with_icon_data(obj);
            }
        }
    }
}

/// Lista os jogos adicionados pelo usuário (sem rodar detecção).
pub fn added_games_read() -> Value {
    let path = games_config_path();
    let mut games: Vec<Value> = Vec::new();
    if let Ok(text) = fs::read_to_string(&path) {
        if let Ok(doc) = serde_json::from_str::<Value>(&text) {
            if let Some(arr) = doc.get("games").and_then(|v| v.as_array()) {
                for item in arr {
                    if let Some(obj) = item.as_object() {
                        let id = obj.get("id").and_then(|v| v.as_str()).unwrap_or("").trim();
                        let name = obj.get("name").and_then(|v| v.as_str()).unwrap_or("").trim();
                        if id.is_empty() || name.is_empty() {
                            continue;
                        }
                        let icon = obj.get("icon").and_then(|v| v.as_str()).unwrap_or("").trim();
                        let stored_path = obj
                            .get("icon_path")
                            .and_then(|v| v.as_str())
                            .unwrap_or("")
                            .trim();
                        let icon_path = if !stored_path.is_empty() {
                            stored_path
                        } else if !icon.starts_with("data:") {
                            icon
                        } else {
                            ""
                        };
                        games.push(json!({
                            "id": id,
                            "name": name,
                            "source": obj.get("source").and_then(|v| v.as_str()).unwrap_or(""),
                            "kind": obj.get("kind").and_then(|v| v.as_str()).unwrap_or(""),
                            "exe": obj.get("exe").and_then(|v| v.as_str()).unwrap_or(""),
                            "detail": obj.get("detail").and_then(|v| v.as_str()).unwrap_or(""),
                            "icon": icon,
                            "icon_path": icon_path,
                        }));
                    }
                }
            }
        }
    }
    let mut result = json!({
        "ok": true,
        "path": path.to_string_lossy(),
        "count": games.len(),
        "games": games,
    });
    embed_games_icons(&mut result);
    result
}

/// Salva a lista de jogos adicionados (JSON `{games:[...]}` ou array direto).
pub fn added_games_save(raw: &str) -> Value {
    let parsed: Value = match serde_json::from_str(raw) {
        Ok(v) => v,
        Err(e) => return json!({"ok": false, "error": format!("JSON inválido: {e}")}),
    };
    let arr = parsed
        .get("games")
        .and_then(|v| v.as_array())
        .cloned()
        .or_else(|| parsed.as_array().cloned())
        .unwrap_or_default();
    let mut clean: Vec<Value> = Vec::new();
    let mut seen: std::collections::HashSet<String> = std::collections::HashSet::new();
    for item in arr {
        let Some(obj) = item.as_object() else { continue };
        let id = obj.get("id").and_then(|v| v.as_str()).unwrap_or("").trim();
        let name = obj.get("name").and_then(|v| v.as_str()).unwrap_or("").trim();
        if id.is_empty() || name.is_empty() || id.len() > 200 || name.len() > 300 {
            continue;
        }
        if !seen.insert(id.to_string()) {
            continue;
        }
        let exe = obj.get("exe").and_then(|v| v.as_str()).unwrap_or("").trim();
        let detail = obj.get("detail").and_then(|v| v.as_str()).unwrap_or("").trim();
        let mut icon = obj.get("icon").and_then(|v| v.as_str()).unwrap_or("").trim();
        let icon_path = obj.get("icon_path").and_then(|v| v.as_str()).unwrap_or("").trim();
        if !icon_path.is_empty() && !icon_path.starts_with("data:") {
            icon = icon_path;
        }
        // Não persiste data URI gigante no games.json; guarda o caminho local
        // (o daemon embute o data URI ao devolver as listas).
        if icon.starts_with("data:") {
            icon = "";
        }
        clean.push(json!({
            "id": id,
            "name": name,
            "source": obj.get("source").and_then(|v| v.as_str()).unwrap_or(""),
            "kind": obj.get("kind").and_then(|v| v.as_str()).unwrap_or(""),
            "exe": exe,
            "detail": detail,
            "icon": icon,
        }));
        if clean.len() >= 200 {
            break;
        }
    }
    let path = games_config_path();
    if let Some(dir) = path.parent() {
        if let Err(e) = fs::create_dir_all(dir) {
            return json!({"ok": false, "error": format!("falha ao criar {}: {e}", dir.display())});
        }
    }
    let text = serde_json::to_string_pretty(&json!({"version": 1, "games": clean}))
        .unwrap_or_else(|_| "{\"games\":[]}".to_string())
        + "\n";
    let tmp = path.with_file_name(format!("games.json.tmp-{}", std::process::id()));
    if let Err(e) = fs::write(&tmp, text) {
        return json!({"ok": false, "error": format!("falha ao gravar {}: {e}", tmp.display())});
    }
    let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(0o644));
    if let Err(e) = fs::rename(&tmp, &path) {
        let _ = fs::remove_file(&tmp);
        return json!({"ok": false, "error": format!("falha ao salvar {}: {e}", path.display())});
    }
    let mut result = json!({
        "ok": true,
        "path": path.to_string_lossy(),
        "count": clean.len(),
        "games": clean,
    });
    embed_games_icons(&mut result);
    result
}

fn run_game_detector(root: &Path, args: &[&str]) -> Value {
    let script = root.join("bin/asustuf-game-detect");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("detector ausente: {}", script.display())});
    }
    let script_s = script.to_string_lossy().to_string();
    let (rc, out, err) = cmd_output(&script_s, args);
    match serde_json::from_str::<Value>(out.trim()) {
        Ok(mut v) => {
            if rc != 0 && v.get("ok").and_then(|x| x.as_bool()) != Some(false) {
                v["ok"] = Value::Bool(false);
            }
            if !err.trim().is_empty() {
                v["stderr"] = Value::String(err.trim().to_string());
            }
            v
        }
        Err(e) => json!({
            "ok": false,
            "error": format!("detector retornou saída inválida (rc={rc}): {e}"),
            "stdout": out.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>(),
            "stderr": err.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>(),
        }),
    }
}

/// Lista jogos instalados (Steam/Proton, Lutris, Heroic, Hytale, desktop,
/// flatpaks/recompilados), com os ícones locais embutidos como data URI.
pub fn installed_games_list(root: &Path) -> Value {
    let mut res = run_game_detector(root, &["--installed"]);
    embed_games_icons(&mut res);
    res
}

/// Detecta somente os jogos que o usuário adicionou na aba Jogos.
pub fn added_games_running(root: &Path) -> Value {
    let cfg = games_config_path();
    let cfg_s = cfg.to_string_lossy().to_string();
    run_game_detector(root, &["--added", "--config", &cfg_s])
}

pub fn eco_refresh_state() -> Value {
    let s = read_control_settings();
    json!({
        "ok": true,
        "enabled": s.get("eco_refresh").and_then(|v| v.as_bool()).unwrap_or(false),
        "path": control_settings_path().to_string_lossy(),
    })
}

pub fn eco_active_now() -> bool {
    let mode = cardwire_get_mode().unwrap_or_default().to_ascii_lowercase();
    if mode == "integrated" {
        return true;
    }
    nvidia_power()
        .get("power_state")
        .and_then(|v| v.as_str())
        .map(|s| s.eq_ignore_ascii_case("d3cold"))
        .unwrap_or(false)
}

/// Alvo de taxa de atualização desejado quando a regra "60 Hz no modo Eco"
/// está ativa: `"60"` em Eco (cardwire Integrated ou dGPU em D3cold) e
/// `"max"` fora dele. Retorna None quando a regra está desativada.
pub fn eco_refresh_desired_target() -> Option<&'static str> {
    let st = eco_refresh_state();
    if st["enabled"] != true {
        return None;
    }
    Some(if eco_active_now() { "60" } else { "max" })
}

pub fn eco_refresh_apply(root: &Path) -> Value {
    let st = eco_refresh_state();
    if st["enabled"] != true {
        return json!({"ok": true, "enabled": false, "skipped": "desativado"});
    }
    let eco = eco_active_now();
    let target = if eco { "60" } else { "max" };
    let disp = display_set_refresh(root, target);
    json!({
        "ok": disp.get("ok").and_then(|v| v.as_bool()).unwrap_or(false),
        "enabled": true,
        "eco_active": eco,
        "target": target,
        "display": disp,
    })
}

pub fn touchpad_event_name() -> Option<String> {
    let rd = fs::read_dir("/sys/class/input").ok()?;
    for e in rd.flatten() {
        let name = e.file_name().to_string_lossy().to_string();
        if !name.starts_with("event") {
            continue;
        }
        if let Some(dev) = read_trim(e.path().join("device/name")) {
            if dev.to_ascii_lowercase().contains("touchpad") {
                return Some(name);
            }
        }
    }
    None
}

pub fn touchpad_state() -> Value {
    let ev = match touchpad_event_name() {
        Some(v) => v,
        None => return json!({"ok": false, "available": false, "enabled": false, "error": "touchpad não encontrado"}),
    };
    let obj = format!("/org/kde/KWin/InputDevice/{ev}");
    let (rc, out, err) = cmd_output(
        "qdbus6",
        &["org.kde.KWin", &obj, "org.freedesktop.DBus.Properties.Get", "org.kde.KWin.InputDevice", "enabled"],
    );
    let enabled = out.trim().ends_with("true");
    json!({
        "ok": rc == 0,
        "available": rc == 0,
        "enabled": enabled,
        "event": ev,
        "error": if rc == 0 { Value::Null } else { json!(err.trim()) },
    })
}

pub fn touchpad_set(enabled: bool) -> Value {
    if touchpad_event_name().is_none() {
        return json!({"ok": false, "available": false, "error": "touchpad não encontrado neste sistema"});
    }
    let method = if enabled { "org.kde.touchpad.enable" } else { "org.kde.touchpad.disable" };
    let (rc, out, err) = cmd_output("qdbus6", &["org.kde.KWin", "/modules/kded_touchpad", method]);
    std::thread::sleep(std::time::Duration::from_millis(150));
    let st = touchpad_state();
    json!({
        "ok": rc == 0 && st["available"] == true && st["enabled"] == enabled,
        "rc": rc,
        "enabled": st["enabled"],
        "state": st,
        "stdout": out.trim(),
        "stderr": err.trim(),
    })
}

pub fn modern_standby_preflight() -> Value {
    let power_state = read_trim("/sys/power/state").unwrap_or_default();
    let disk = read_trim("/sys/power/disk").unwrap_or_default();
    let resume = read_trim("/sys/power/resume").unwrap_or_default();
    let cmdline = read_trim("/proc/cmdline").unwrap_or_default();
    let mem_kb = fs::read_to_string("/proc/meminfo")
        .ok()
        .and_then(|s| {
            s.lines()
                .find(|l| l.starts_with("MemTotal:"))
                .and_then(|l| l.split_whitespace().nth(1))
                .and_then(|v| v.parse::<i64>().ok())
        })
        .unwrap_or(0);
    let mut swap_non_zram_kb = 0i64;
    if let Ok(s) = fs::read_to_string("/proc/swaps") {
        for line in s.lines().skip(1) {
            let f: Vec<&str> = line.split_whitespace().collect();
            if f.len() >= 3 && !f[0].contains("zram") {
                swap_non_zram_kb += f[2].parse::<i64>().unwrap_or(0);
            }
        }
    }
    let checks = vec![
        json!({"id": "disk", "label": "Hibernação suportada pelo kernel", "ok": power_state.split_whitespace().any(|x| x == "disk") && !disk.is_empty(), "detail": power_state}),
        json!({"id": "resume", "label": "Dispositivo de retomada configurado", "ok": !resume.is_empty() && resume != "0:0", "detail": resume}),
        json!({"id": "cmdline", "label": "Parâmetros resume no kernel", "ok": cmdline.contains("resume="), "detail": if cmdline.contains("resume=") { "resume= presente" } else { "resume= ausente" }}),
        json!({"id": "swap", "label": "Swap em disco suficiente para hibernar", "ok": mem_kb > 0 && swap_non_zram_kb >= mem_kb, "detail": format!("swap em disco {} GiB / RAM {} GiB", (swap_non_zram_kb as f64 / 1048576.0 * 10.0).round() / 10.0, (mem_kb as f64 / 1048576.0 * 10.0).round() / 10.0)}),
    ];
    let ok = checks.iter().all(|c| c["ok"] == true);
    json!({"ok": ok, "checks": checks, "mem_kb": mem_kb, "swap_non_zram_kb": swap_non_zram_kb})
}

pub fn modern_standby_state() -> Value {
    let path = "/etc/systemd/sleep.conf.d/10-asustuf-modern-standby.conf";
    let text = fs::read_to_string(path).unwrap_or_default();
    let enabled = text.contains("managed by asustuf-helper modern-standby") && text.contains("AllowSuspendThenHibernate=yes");
    let delay_min = text.lines().find_map(|l| {
        let t = l.trim();
        t.strip_prefix("HibernateDelaySec=").and_then(|v| v.trim().strip_suffix("min")).and_then(|v| v.parse::<u64>().ok())
    }).unwrap_or(60);
    let pre = modern_standby_preflight();
    json!({
        "ok": true,
        "available": pre["ok"] == true,
        "enabled": enabled,
        "delay_min": delay_min,
        "path": path,
        "preflight": pre,
    })
}

pub fn shortcut_state() -> Value {
    match shortcut::resolve_desktop_user() {
        Ok(user) => shortcut::shortcut_state_at(&user.home),
        Err(e) => json!({
            "ok": false,
            "available": false,
            "enabled": false,
            "owner": "nenhum",
            "shortcut": shortcut::SHORTCUT_KEY,
            "rog_shortcut": "",
            "tuf_shortcut": "",
            "both_active": false,
            "warning": Value::Null,
            "error": e,
        }),
    }
}

pub fn manual_mode_state() -> Value {
    let path = PathBuf::from("/var/lib/asustuf/manual-mode.json");
    let st = fs::read_to_string(&path).ok().and_then(|s| serde_json::from_str::<Value>(&s).ok());
    let current = canonical_profile();
    let profiles = st.as_ref().and_then(|v| v.get("profiles"));
    if let Some(profs) = profiles {
        let cur = profs.get(&current).cloned().unwrap_or(Value::Null);
        let active = cur.get("active").and_then(|v| v.as_bool()).unwrap_or(false);
        return json!({
            "ok": true,
            "version": 2,
            "active": active,
            "current_profile": current,
            "values": if active { cur.get("values").cloned().unwrap_or(Value::Null) } else { Value::Null },
            "curves": if active { cur.get("curves").cloned().unwrap_or(Value::Null) } else { Value::Null },
            "previous": cur.get("previous").cloned().unwrap_or(Value::Null),
            "profiles": profs,
            "path": path.to_string_lossy(),
        });
    }
    let leg_active = st.as_ref().and_then(|v| v.get("active")).and_then(|v| v.as_bool()).unwrap_or(false);
    let leg_values = st.as_ref().and_then(|v| v.get("values")).cloned().unwrap_or(Value::Null);
    let leg_previous = st.as_ref().and_then(|v| v.get("previous")).cloned().unwrap_or(Value::Null);
    let mut leg_profiles = serde_json::Map::new();
    if leg_active {
        leg_profiles.insert(current.clone(), json!({
            "active": true,
            "values": leg_values,
            "curves": Value::Null,
            "previous": {"attrs": leg_previous.clone(), "curves": Value::Null},
        }));
    }
    json!({
        "ok": true,
        "version": 1,
        "active": leg_active,
        "current_profile": current,
        "values": leg_values,
        "curves": Value::Null,
        "previous": leg_previous,
        "profiles": Value::Object(leg_profiles),
        "path": path.to_string_lossy(),
    })
}

pub fn system_config_state() -> Value {
    let tp = touchpad_state();
    let ms = modern_standby_state();
    let sc = shortcut_state();
    json!({
        "ok": true,
        "touchpad": tp,
        "modern_standby": ms,
        "shortcut": sc,
    })
}

pub fn keyboard_rgb_state(root: &Path) -> Value {
    let script = root.join("bin/asustuf-keyboard-rgb");
    if !script.is_file() {
        return json!({"ok": false, "available": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["status"]);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                v["stderr"] = Value::String(err.trim().to_string());
            }
            v
        }
        Err(e) => json!({"ok": false, "available": false, "rc": rc,
                         "error": format!("saida invalida: {e}"), "stdout": out.trim(), "stderr": err.trim()}),
    }
}

pub fn brightness_state(root: &Path) -> Value {
    let script = root.join("bin/asustuf-brightness");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["status", "--json"]);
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

pub fn gamevisual_modes(root: &Path) -> Value {
    let path = root.join("gamevisual/index.json");
    match fs::read_to_string(&path).ok().and_then(|s| serde_json::from_str::<Value>(&s).ok()) {
        Some(v) => v,
        None => json!({"error": format!("nao foi possivel ler {}", path.display()), "modes": []}),
    }
}

pub fn gamevisual_status(root: &Path) -> Value {
    let script = root.join("bin/asustuf-gamevisual");
    if !script.is_file() {
        return json!({"ok": false, "error": format!("script ausente: {}", script.display())});
    }
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["status", "--json"]);
    match serde_json::from_str::<Value>(&out) {
        Ok(mut v) => {
            if rc != 0 {
                v["ok"] = Value::Bool(false);
                v["stderr"] = Value::String(err);
            }
            v
        }
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out, "stderr": err}),
    }
}

pub fn gamevisual_apply(root: &Path, mode: &str, tradeoff: &str) -> Value {
    let valid_mode = gamevisual_modes(root)
        .get("modes")
        .and_then(|m| m.as_array())
        .map(|a| a.iter().any(|m| m.get("id").and_then(|v| v.as_str()) == Some(mode)))
        .unwrap_or(false);
    if !valid_mode {
        return json!({"ok": false, "error": format!("modo GameVisual invalido: {mode}")});
    }
    if tradeoff != "preferEfficiency" && tradeoff != "preferAccuracy" {
        return json!({"ok": false, "error": format!("tradeoff invalido: {tradeoff}")});
    }
    let script = root.join("bin/asustuf-gamevisual");
    let (rc, out, err) = cmd_output(
        script.to_str().unwrap_or(""),
        &["apply", mode, "--tradeoff", tradeoff, "--json"],
    );
    match serde_json::from_str::<Value>(&out) {
        Ok(v) => v,
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out, "stderr": err}),
    }
}

pub fn gamevisual_revert(root: &Path) -> Value {
    let script = root.join("bin/asustuf-gamevisual");
    let (rc, out, err) = cmd_output(script.to_str().unwrap_or(""), &["revert", "--json"]);
    match serde_json::from_str::<Value>(&out) {
        Ok(v) => v,
        Err(e) => json!({"ok": false, "rc": rc, "error": format!("saida invalida: {e}"), "stdout": out, "stderr": err}),
    }
}

fn audio_base() -> PathBuf {
    desktop_home().join(".var/app/com.github.wwmm.easyeffects/data/easyeffects")
}

fn list_json_names(dir: &Path) -> Vec<String> {
    let mut v: Vec<String> = Vec::new();
    if let Ok(rd) = fs::read_dir(dir) {
        for e in rd.flatten() {
            let p = e.path();
            if p.extension().and_then(|s| s.to_str()) == Some("json") {
                if let Some(stem) = p.file_stem().and_then(|s| s.to_str()) {
                    v.push(stem.to_string());
                }
            }
        }
    }
    v.sort();
    v
}

fn autoload_summary(dir: &Path) -> Vec<String> {
    let mut v = Vec::new();
    if let Ok(rd) = fs::read_dir(dir) {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            let device = name.trim_end_matches(".json").rsplit(':').next().unwrap_or(&name).to_string();
            let mut summary = name.clone();
            if let Some(text) = read_trim(e.path()) {
                if let Ok(j) = serde_json::from_str::<Value>(&text) {
                    let preset = j["preset-name"].as_str().unwrap_or("?");
                    let dev = j["device"].as_str().unwrap_or("");
                    summary = if dev.is_empty() {
                        format!("{device} -> {preset}")
                    } else {
                        format!("{device} ({dev}) -> {preset}")
                    };
                }
            }
            v.push(summary);
        }
    }
    v.sort();
    v
}

pub fn audio_basic() -> Value {
    let base = audio_base();
    json!({
        "easyeffects_dir": base.to_string_lossy(),
        "output_presets": list_json_names(&base.join("output")),
        "input_presets": list_json_names(&base.join("input")),
        "autoload_output": autoload_summary(&base.join("autoload/output")),
        "autoload_input": autoload_summary(&base.join("autoload/input")),
        "irs": list_json_names(&base.join("irs")),
        "running": process_running("easyeffects"),
    })
}

fn flatpak_ee(args: &[&str]) -> (i32, String, String) {
    let mut full = vec!["run", "--command=easyeffects", "com.github.wwmm.easyeffects"];
    full.extend_from_slice(args);
    cmd_output("flatpak", &full)
}

pub fn audio_runtime() -> Value {
    let mut v = audio_basic();
    let running = v["running"].as_bool().unwrap_or(false);
    if !running {
        v["bypass_code"] = Value::Null;
        v["bypass_rc"] = json!(-1);
        v["bypass_error"] = json!("Easy Effects parado");
        v["effects_enabled"] = json!(false);
        v["last_loaded"] = json!("");
        v["active_output_preset"] = Value::Null;
        v["active_input_preset"] = Value::Null;
        v["presets_cli"] = json!("");
        v["synced"] = json!(true);
        return v;
    }
    // Consulta em paralelo (flatpak run leva ~0,2 s cada)
    let h_b = std::thread::spawn(|| flatpak_ee(&["-b", "3"]));
    let h_s = std::thread::spawn(|| flatpak_ee(&["-s"]));
    let h_p = std::thread::spawn(|| flatpak_ee(&["-p"]));
    let (brc, bout, berr) = h_b.join().unwrap_or((-1, String::new(), "thread falhou".into()));
    let (src, sout, _serr) = h_s.join().unwrap_or((-1, String::new(), String::new()));
    let (prc, pout, _perr) = h_p.join().unwrap_or((-1, String::new(), String::new()));
    let bypass_code = bout.trim().parse::<i32>().ok();
    let last_loaded = if src == 0 { sout.trim().to_string() } else { String::new() };
    let mut active_output: Option<String> = None;
    let mut active_input: Option<String> = None;
    for line in last_loaded.lines() {
        let t = line.trim();
        if let Some(v) = t.strip_prefix("output:") {
            active_output = Some(v.trim().to_string());
        } else if let Some(v) = t.strip_prefix("input:") {
            active_input = Some(v.trim().to_string());
        }
    }
    v["bypass_code"] = json!(bypass_code);
    v["bypass_rc"] = json!(brc);
    v["bypass_error"] = json!(if brc != 0 { berr.trim() } else { "" });
    // 2 = efeitos ativos (sem bypass); 1 = bypass ativo
    v["effects_enabled"] = json!(bypass_code == Some(2));
    v["last_loaded"] = json!(last_loaded);
    v["active_output_preset"] = active_output.map(|s| json!(s)).unwrap_or(Value::Null);
    v["active_input_preset"] = active_input.map(|s| json!(s)).unwrap_or(Value::Null);
    v["presets_cli"] = json!(if prc == 0 { pout.trim() } else { "" });
    v["synced"] = json!(brc == 0 && src == 0);
    v
}

pub fn audio_load_preset(preset: &str) -> Value {
    let basic = audio_basic();
    let mut all: Vec<String> = Vec::new();
    for key in ["output_presets", "input_presets"] {
        if let Some(arr) = basic[key].as_array() {
            for v in arr {
                if let Some(s) = v.as_str() {
                    all.push(s.to_string());
                }
            }
        }
    }
    if !all.iter().any(|p| p == preset) {
        return json!({"ok": false, "error": format!("preset desconhecido: {preset}"), "available": all});
    }
    let (rc, out, err) = flatpak_ee(&["-l", preset]);
    let (lrc, lout, lerr) = flatpak_ee(&["-s"]);
    json!({
        "ok": rc == 0 && !out.to_lowercase().contains("error"),
        "preset": preset,
        "rc": rc,
        "stdout": out.trim(),
        "stderr": err.trim(),
        "last_loaded": if lrc == 0 { lout.trim().to_string() } else { lerr.trim().to_string() },
    })
}

pub fn audio_set_bypass(enable_bypass: bool) -> Value {
    let arg = if enable_bypass { "1" } else { "2" };
    let (rc, out, err) = flatpak_ee(&["-b", arg]);
    let (crc, cout, _cerr) = flatpak_ee(&["-b", "3"]);
    let code = cout.trim().parse::<i32>().ok();
    json!({
        "ok": rc == 0,
        "requested_bypass": enable_bypass,
        "rc": rc,
        "stdout": out.trim(),
        "stderr": err.trim(),
        "bypass_code": code,
        "effects_enabled": code == Some(2),
        "read_rc": crc,
    })
}

fn battery_info() -> Value {
    let mut batteries = Vec::new();
    let mut mains = Vec::new();
    if let Ok(rd) = fs::read_dir("/sys/class/power_supply") {
        for e in rd.flatten() {
            let ty = read_trim(e.path().join("type")).unwrap_or_default();
            let name = e.file_name().to_string_lossy().to_string();
            if ty == "Battery" {
                batteries.push(json!({
                    "name": name,
                    "capacity": read_trim(e.path().join("capacity")).and_then(|s| s.parse::<i64>().ok()),
                    "status": read_trim(e.path().join("status")),
                    "power_now": read_trim(e.path().join("power_now")).and_then(|s| s.parse::<i64>().ok()),
                    "energy_now": read_trim(e.path().join("energy_now")).and_then(|s| s.parse::<i64>().ok()),
                    "energy_full": read_trim(e.path().join("energy_full")).and_then(|s| s.parse::<i64>().ok()),
                    "cycle_count": read_trim(e.path().join("cycle_count")).and_then(|s| s.parse::<i64>().ok()),
                }));
            } else if ty == "Mains" {
                mains.push(json!({
                    "name": name,
                    "online": read_trim(e.path().join("online")).map(|s| s == "1").unwrap_or(false),
                }));
            }
        }
    }
    let on_ac = mains.iter().any(|m| m["online"] == true);
    json!({"on_ac": on_ac, "mains": mains, "batteries": batteries})
}

fn monitoring() -> Value {
    // hwmon
    let mut hwmons = Vec::new();
    if let Ok(rd) = fs::read_dir("/sys/class/hwmon") {
        let mut dirs: Vec<PathBuf> = rd.flatten().map(|e| e.path()).collect();
        dirs.sort();
        for dir in dirs {
            let name = read_trim(dir.join("name")).unwrap_or_else(|| "?".into());
            let mut temps = Vec::new();
            let mut fans = Vec::new();
            let mut pwms = Vec::new();
            if let Ok(files) = fs::read_dir(&dir) {
                let mut names: Vec<String> = files
                    .flatten()
                    .map(|e| e.file_name().to_string_lossy().to_string())
                    .collect();
                names.sort();
                for f in names {
                    if f.starts_with("temp") && f.ends_with("_input") {
                        let idx = &f[4..f.len() - 6];
                        if let Some(v) = read_trim(dir.join(&f)).and_then(|s| s.parse::<f64>().ok()) {
                            let label = read_trim(dir.join(format!("temp{idx}_label")))
                                .unwrap_or_else(|| format!("temp{idx}"));
                            temps.push(json!({"label": label, "celsius": (v / 1000.0 * 10.0).round() / 10.0}));
                        }
                    } else if f.starts_with("fan") && f.ends_with("_input") {
                        let idx = &f[3..f.len() - 6];
                        if let Some(v) = read_trim(dir.join(&f)).and_then(|s| s.parse::<i64>().ok()) {
                            let label = read_trim(dir.join(format!("fan{idx}_label")))
                                .unwrap_or_else(|| format!("fan{idx}"));
                            fans.push(json!({"label": label, "rpm": v}));
                        }
                    } else if f.starts_with("pwm") && f.ends_with("_enable") {
                        if let Some(v) = read_trim(dir.join(&f)) {
                            pwms.push(json!({"control": f, "value": v}));
                        }
                    }
                }
            }
            if !temps.is_empty() || !fans.is_empty() || !pwms.is_empty() {
                hwmons.push(json!({"name": name, "temps": temps, "fans": fans, "pwm_controls": pwms}));
            }
        }
    }
    let loadavg = read_trim("/proc/loadavg").unwrap_or_default();
    let meminfo = fs::read_to_string("/proc/meminfo").unwrap_or_default();
    let mut mem_total_kb = 0i64;
    let mut mem_avail_kb = 0i64;
    for l in meminfo.lines() {
        let mut it = l.split_whitespace();
        let k = it.next().unwrap_or("");
        let v = it.next().and_then(|x| x.parse::<i64>().ok()).unwrap_or(0);
        if k == "MemTotal:" {
            mem_total_kb = v;
        } else if k == "MemAvailable:" {
            mem_avail_kb = v;
        }
    }
    let uptime = read_trim("/proc/uptime")
        .and_then(|s| s.split_whitespace().next().and_then(|x| x.parse::<f64>().ok()))
        .unwrap_or(0.0);
    let cpuinfo = fs::read_to_string("/proc/cpuinfo").unwrap_or_default();
    let mut cpu_model = String::new();
    for l in cpuinfo.lines() {
        if cpu_model.is_empty() && l.starts_with("model name") {
            cpu_model = l.split(':').nth(1).unwrap_or("").trim().to_string();
        }
    }
    let cpu_count = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(0);
    let cpu_freq_mhz = read_trim("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq")
        .and_then(|s| s.parse::<f64>().ok())
        .map(|khz| (khz / 1000.0).round() as i64)
        .or_else(|| {
            cpuinfo
                .lines()
                .find(|l| l.starts_with("cpu MHz"))
                .and_then(|l| l.split(':').nth(1))
                .and_then(|v| v.trim().parse::<f64>().ok())
                .map(|m| m.round() as i64)
        })
        .unwrap_or(0);
    let load1 = loadavg
        .split_whitespace()
        .next()
        .and_then(|x| x.parse::<f64>().ok())
        .unwrap_or(0.0);
    let cpu_load_pct = if cpu_count > 0 {
        ((load1 / cpu_count as f64 * 1000.0).round()) / 10.0
    } else {
        0.0
    };
    let (df_rc, df_out, _) = cmd_output("df", &["-k", "/"]);
    let df_line = df_out.lines().last().unwrap_or("");
    let df_fields: Vec<&str> = df_line.split_whitespace().collect();
    let (storage_total_gb, storage_used_gb, storage_used_pct) = if df_rc == 0 && df_fields.len() >= 4 {
        let total_kb = df_fields[1].parse::<f64>().unwrap_or(0.0);
        let used_kb = df_fields[2].parse::<f64>().unwrap_or(0.0);
        let total_gb = (total_kb / 1024.0 / 1024.0 * 10.0).round() / 10.0;
        let used_gb = (used_kb / 1024.0 / 1024.0 * 10.0).round() / 10.0;
        let pct = if total_kb > 0.0 { (used_kb * 1000.0 / total_kb).round() / 10.0 } else { 0.0 };
        (total_gb, used_gb, pct)
    } else {
        (0.0, 0.0, 0.0)
    };
    json!({
        "hwmon": hwmons,
        "loadavg": loadavg,
        "mem_total_kb": mem_total_kb,
        "mem_available_kb": mem_avail_kb,
        "mem_used_pct": if mem_total_kb > 0 { ((mem_total_kb - mem_avail_kb) as f64 * 1000.0 / mem_total_kb as f64).round() / 10.0 } else { 0.0 },
        "uptime_sec": uptime.round() as i64,
        "cpu_count": cpu_count,
        "cpu_model": cpu_model,
        "cpu_freq_mhz": cpu_freq_mhz,
        "cpu_load_pct": cpu_load_pct,
        "storage_total_gb": storage_total_gb,
        "storage_used_gb": storage_used_gb,
        "storage_used_pct": storage_used_pct,
    })
}

pub fn ppd_get() -> Option<String> {
    let (rc, out, _) = cmd_output("powerprofilesctl", &["get"]);
    if rc == 0 {
        Some(out.trim().to_string())
    } else {
        None
    }
}

/// Mapeia fatos reais detectados no aparelho + saída do `asustuf-mux-compat
/// status --json` para o objeto `capabilities` consumido pela UI.
///
/// Regra central: nenhuma capacidade é inferida por nome comercial/pesquisa;
/// cada campo só é verdadeiro quando o backend/atributo/serviço correspondente
/// foi realmente detectado. O MUX ao vivo exige modelo FX507VV exato E compat
/// disponível/ready, mesmo que um display MUX físico seja detectado em outro SKU.
pub fn capabilities_from_facts(facts: &Value, compat: &Value) -> Value {
    let model = facts.get("model").and_then(|v| v.as_str()).unwrap_or("").trim().to_string();
    let vendor = facts.get("vendor").and_then(|v| v.as_str()).unwrap_or("").to_uppercase();
    let is_asus = vendor.contains("ASUS") || vendor.contains("ASUSTEK");

    let compat_available = compat.get("available").and_then(|v| v.as_bool()).unwrap_or(false);
    let compat_state = compat.get("state").and_then(|v| v.as_str()).unwrap_or("unknown").to_string();
    let compat_model_ok = compat.get("model_supported").and_then(|v| v.as_bool());
    let exact_model = mux::model_is_fx507vv(&model);
    let model_supported = is_asus && exact_model && compat_model_ok.unwrap_or(true);

    let edp = facts.pointer("/gpu/edp_connectors").and_then(|v| v.as_array());
    let (mut edp_igpu, mut edp_dgpu) = (false, false);
    if let Some(arr) = edp {
        for c in arr {
            match c.get("gpu").and_then(|v| v.as_str()) {
                Some("igpu") => edp_igpu = true,
                Some("dgpu") => edp_dgpu = true,
                _ => {}
            }
        }
    }
    let compat_display = compat.get("display_mux_detected").and_then(|v| v.as_bool());
    let display_mux_detected = is_asus && compat_display.unwrap_or(edp_igpu && edp_dgpu);

    let live_mux = is_asus
        && exact_model
        && model_supported
        && compat_available
        && matches!(compat_state.as_str(), "ready" | "loaded")
        && display_mux_detected;

    let asusd_active = facts.get("asusd").and_then(|v| v.as_bool()) == Some(true)
        || facts.pointer("/services/asusd").and_then(|v| v.as_str()) == Some("active")
        || facts.pointer("/asusctl/asusd").and_then(|v| v.as_str()) == Some("active");
    let asusd_installed = facts.get("asusd_present").and_then(|v| v.as_bool()).unwrap_or(false);
    let asusd = is_asus && (asusd_active || asusd_installed);

    let fan_curves_ok = facts.pointer("/asusctl/fan_curves/ok").and_then(|v| v.as_bool()) == Some(true);
    let fan_curves = is_asus && asusd && fan_curves_ok;

    let cw_available = facts.pointer("/cardwire/available").and_then(|v| v.as_bool()) == Some(true);
    let cw_present = facts.get("cardwire_present").and_then(|v| v.as_bool()).unwrap_or(false);
    let cardwire = is_asus && (cw_available || cw_present);

    let battery_attr = facts.get("battery_limit_attr").and_then(|v| v.as_bool()).unwrap_or(false);
    let battery_info_ok = facts.pointer("/battery/supported").and_then(|v| v.as_bool()) == Some(true);
    let battery_limit = is_asus && (battery_attr || battery_info_ok);

    // Atributos reais: sysfs asus-armoury tem prioridade; `asusctl armoury list`
    // (somente leitura) complementa nomes detectados via asusd. A presença de um
    // atributo específico é o que conta, não o modelo comercial.
    let sysfs_attrs = facts.get("asus_attrs").and_then(|v| v.as_object());
    let armoury_attrs = facts.pointer("/armoury_list/attributes").and_then(|v| v.as_object());
    let has_attr = |k: &str| {
        sysfs_attrs.map(|m| m.contains_key(k)).unwrap_or(false)
            || armoury_attrs.map(|m| m.contains_key(k)).unwrap_or(false)
    };
    let panel_overdrive = is_asus && has_attr("panel_overdrive");

    // RGB: o mapa `aura_support.ron` da versão instalada do asusd só promete
    // Aura quando o modelo consta exatamente nele; o fallback sysfs vale só
    // quando o backend real de status reporta ok+available (atributo seguro).
    let keyboard_rgb_sysfs = is_asus
        && facts.pointer("/keyboard_rgb/ok").and_then(|v| v.as_bool()) == Some(true)
        && facts.pointer("/keyboard_rgb/available").and_then(|v| v.as_bool()) == Some(true);
    let aura_matched = facts
        .pointer("/aura_support/matched")
        .map(|v| v.is_object())
        .unwrap_or(false);
    let aura = is_asus && asusd_active && aura_matched;
    let keyboard_rgb = is_asus && (keyboard_rgb_sysfs || aura);

    let p_total = facts.pointer("/cpu_cores/p_total").and_then(|v| v.as_u64()).unwrap_or(0);
    let e_total = facts.pointer("/cpu_cores/e_total").and_then(|v| v.as_u64()).unwrap_or(0);
    let cpu_p_e_cores = facts.pointer("/cpu_cores/ok").and_then(|v| v.as_bool()) == Some(true)
        && p_total > 0
        && e_total > 0;

    let kwin_running = facts.get("kwin_running").and_then(|v| v.as_bool()).unwrap_or(false);
    let kscreen_tools = facts.get("kscreen_tools").and_then(|v| v.as_bool()).unwrap_or(false);
    let gamevisual = is_asus
        && facts.pointer("/gamevisual/ok").and_then(|v| v.as_bool()) == Some(true)
        && kwin_running
        && kscreen_tools;

    let display_refresh = facts.pointer("/display/ok").and_then(|v| v.as_bool()) == Some(true)
        && facts.pointer("/display/supports_60hz").and_then(|v| v.as_bool()) == Some(true)
        && kwin_running
        && kscreen_tools;

    let manual_attrs = ["ppt_pl1_spl", "ppt_pl2_sppt", "nv_dynamic_boost", "nv_temp_target"]
        .iter()
        .all(|k| has_attr(k));
    let manual_mode = is_asus && asusd && fan_curves && manual_attrs;

    json!({
        "model": model,
        "vendor": vendor,
        "is_asus": is_asus,
        "model_supported": model_supported,
        "compat_available": compat_available,
        "compat_state": compat_state,
        "compat_reasons": compat.get("reasons").cloned().unwrap_or_else(|| json!([])),
        "live_mux": live_mux,
        "display_mux_detected": display_mux_detected,
        "cardwire": cardwire,
        "asusd": asusd,
        "fan_curves": fan_curves,
        "battery_limit": battery_limit,
        "panel_overdrive": panel_overdrive,
        "keyboard_rgb": keyboard_rgb,
        "keyboard_rgb_sysfs": keyboard_rgb_sysfs,
        "aura": aura,
        "cpu_p_e_cores": cpu_p_e_cores,
        "gamevisual": gamevisual,
        "display_refresh": display_refresh,
        "manual_mode": manual_mode,
    })
}

/// Snapshot completo do sistema. `read_running_dsdt` só funciona como root.
pub fn status_snapshot(root: &Path, read_running_dsdt: bool) -> Value {
    // status_snapshot é chamado pela UI a cada atualização; várias leituras
    // dependem de subprocessos lentos (Easy Effects/Flatpak, asusctl,
    // kscreen-doctor, scripts Python). Execute os grupos independentes em
    // paralelo para não segurar a UI por ~2 s.
    let h_audio = std::thread::spawn(audio_runtime);
    let h_asus = std::thread::spawn(asusctl_state);
    let h_asus_info = std::thread::spawn(asusctl::asusctl_info);
    let h_armoury = std::thread::spawn(asusctl::armoury_list);
    let h_nv = std::thread::spawn(nvidia_telemetry);
    let root_a = root.to_path_buf();
    let h_core = std::thread::spawn(move || {
        (
            cardwire_state(),
            eco_status(&root_a),
            policy_auto_status(&root_a),
            wake_checks(read_running_dsdt),
            monitoring(),
        )
    });
    let root_b = root.to_path_buf();
    let h_brightness = { let r = root_b.clone(); std::thread::spawn(move || brightness_state(&r)) };
    let h_gamevisual = { let r = root_b.clone(); std::thread::spawn(move || gamevisual_status(&r)) };
    let h_keyrgb = { let r = root_b.clone(); std::thread::spawn(move || keyboard_rgb_state(&r)) };
    let h_cpucores = { let r = root_b.clone(); std::thread::spawn(move || cpu_cores_state(&r)) };
    let h_display = { let r = root_b.clone(); std::thread::spawn(move || display_mode_state(&r)) };
    let h_syscfg = std::thread::spawn(system_config_state);
    let root_c = root.to_path_buf();
    // Consulta fresca a cada snapshot: instalar/remover/recompilar o módulo
    // no mesmo kernel precisa refletir imediatamente em missing_module/ready.
    let h_compat = std::thread::spawn(move || {
        mux::compat_status(&mux::driver_root_trusted(&root_c))
    });

    let abi = module_abi(root);
    let driver = nvidia_driver_version();
    let batt = battery_info();
    let timestamp_epoch = now_epoch();
    let on_ac = batt["on_ac"].clone();
    let attrs = asus_attrs();
    let ppd = ppd_get();
    let model = read_trim("/sys/class/dmi/id/product_name").unwrap_or_default();
    let vendor = read_trim("/sys/class/dmi/id/sys_vendor").unwrap_or_default();
    let product_family = read_trim("/sys/class/dmi/id/product_family").unwrap_or_default();
    let board_name = read_trim("/sys/class/dmi/id/board_name").unwrap_or_default();
    let product_id = read_trim("/sys/class/dmi/id/product_id").unwrap_or_default();
    let edp = edp_connectors();
    let kwin_pid_val = kwin_pid();

    let audio = h_audio.join().unwrap_or_else(|_| json!({"ok": false, "error": "audio thread falhou"}));
    let asusctl = h_asus.join().unwrap_or_else(|_| json!({"ok": false, "error": "asusctl thread falhou"}));
    let asus_info = h_asus_info.join().unwrap_or_else(|_| json!({"ok": false, "error": "asusctl info thread falhou"}));
    let armoury_list = h_armoury.join().unwrap_or_else(|_| json!({"ok": false, "attributes": {}, "error": "armoury list thread falhou"}));
    let nvidia_telemetry_val = h_nv.join().unwrap_or(Value::Null);
    let (cardwire, eco_boot, policy_auto, wake, monitoring_val) = h_core.join().unwrap_or_else(|_| (
        json!({"ok": false, "error": "core thread falhou"}), Value::Null, Value::Null, Value::Null, Value::Null));
    let brightness = h_brightness.join().unwrap_or(Value::Null);
    let gamevisual = h_gamevisual.join().unwrap_or(Value::Null);
    let keyboard_rgb = h_keyrgb.join().unwrap_or(Value::Null);
    let cpu_cores = h_cpucores.join().unwrap_or(Value::Null);
    let display = h_display.join().unwrap_or(Value::Null);
    let system_config = h_syscfg.join().unwrap_or(Value::Null);
    let compat = h_compat.join().unwrap_or_else(|_| {
        json!({"available": false, "state": "thread_failed", "reasons": ["thread de compat falhou"]})
    });

    let ee_running = audio["running"].clone();
    let asusd_svc = systemd_active("asusd");
    let ppd_svc = systemd_active("power-profiles-daemon");
    let cardwired_svc = systemd_active("cardwired");
    let policy_svc = systemd_active(POLICY_UNIT);
    let services = json!({
        "asusd": asusd_svc,
        "power-profiles-daemon": ppd_svc,
        "cardwired": cardwired_svc,
        "asustuf-policy": policy_svc,
        "easyeffects_running": ee_running,
    });

    let cardwire_present = command_exists("cardwire")
        && (cardwire.get("available").and_then(|v| v.as_bool()) == Some(true)
            || unit_file_exists("cardwired.service"));
    let asusd_present = asusd_svc == "active" || unit_file_exists("asusd.service")
        || asusctl.get("asusd").and_then(|v| v.as_str()) == Some("active");
    // Identidade primária é DMI; `asusctl info` só complementa board/família.
    let effective_board = if !board_name.is_empty() {
        board_name.clone()
    } else {
        asus_info.get("board_name").and_then(|v| v.as_str()).unwrap_or("").to_string()
    };
    let effective_family = if !product_family.is_empty() {
        product_family.clone()
    } else {
        asus_info.get("product_family").and_then(|v| v.as_str()).unwrap_or("").to_string()
    };
    let aura_support = asusctl::aura_support_state(
        Path::new("/usr/share/asusd/aura_support.ron"),
        &model,
        &effective_board,
        &product_id,
    );
    let facts = json!({
        "model": model,
        "vendor": vendor,
        "product_family": effective_family,
        "board_name": effective_board,
        "product_id": product_id,
        "gpu": {
            "edp_connectors": &edp,
            "nvidia_driver": driver,
        },
        "cardwire": &cardwire,
        "cardwire_present": cardwire_present,
        "asus_attrs": &attrs,
        "armoury_list": &armoury_list,
        "aura_support": &aura_support,
        "asus_info": &asus_info,
        "asusd_present": asusd_present,
        "services": &services,
        "asusctl": &asusctl,
        "battery_limit_attr": battery_limit_attr_present(),
        "keyboard_rgb": &keyboard_rgb,
        "cpu_cores": &cpu_cores,
        "display": &display,
        "gamevisual": &gamevisual,
        "kwin_running": kwin_pid_val.is_some(),
        "kscreen_tools": command_exists("kscreen-doctor"),
    });
    let mut capabilities = capabilities_from_facts(&facts, &compat);
    if let Some(obj) = capabilities.as_object_mut() {
        obj.insert(
            "mux_consent".into(),
            mux::consent_status_at(Path::new(mux::MUX_CONSENT_PATH), &model, true),
        );
    }

    json!({
        "ok": true,
        "version": env!("CARGO_PKG_VERSION"),
        "timestamp_epoch": timestamp_epoch,
        "root": root.to_string_lossy(),
        "system": {
            "model": model,
            "vendor": vendor,
            "product_family": effective_family,
            "board_name": effective_board,
            "product_id": product_id,
            "bios": read_trim("/sys/class/dmi/id/bios_version"),
            "kernel": read_trim("/proc/sys/kernel/osrelease"),
            "boot_id": read_trim("/proc/sys/kernel/random/boot_id"),
        },
        "capabilities": capabilities,
        "asus_info": asus_info,
        "armoury_list": armoury_list,
        "aura_support": aura_support,
        "gpu": {
            "panel_mux": panel_mux_state(),
            "edp_connectors": edp,
            "nvidia": nvidia_power(),
            "nvidia_driver": driver,
            "module_abi": abi,
            "abi_ok": driver.is_some() && driver == abi,
            "module_loaded": module_loaded(),
            "asustufmux_proc": Path::new("/proc/asustufmux").exists(),
            "kwin_pid": kwin_pid_val,
        },
        "asus_attrs": attrs,
        "power": {
            "on_ac": on_ac,
            "battery": batt,
            "ppd_profile": ppd,
            "platform_profile": read_trim("/sys/firmware/acpi/platform_profile"),
            "platform_profile_choices": read_trim("/sys/firmware/acpi/platform_profile_choices"),
            "epp": read_trim("/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference"),
        },
        "asusctl": asusctl,
        "nvidia_telemetry": nvidia_telemetry_val,
        "cardwire": cardwire,
        "eco_boot": eco_boot,
        "policy_auto": policy_auto,
        "brightness": brightness,
        "gamevisual": gamevisual,
        "audio": audio,
        "keyboard_rgb": keyboard_rgb,
        "cpu_cores": cpu_cores,
        "display": display,
        "eco_refresh": eco_refresh_state(),
        "system_config": system_config,
        "manual_mode": manual_mode_state(),
        "wake": wake,
        "monitoring": monitoring_val,
        "services": services
    })
}

/// Atualizações gerenciadas pelo gerenciador da distro (CachyOS/Arch/Flatpak).
pub fn check_updates() -> Value {
    let (p_rc, p_out, p_err) = cmd_output("checkupdates", &[]);
    let pacman = if p_rc == 0 {
        json!({"available": true, "count": p_out.lines().filter(|l| !l.trim().is_empty()).count(), "lines": p_out.lines().take(200).collect::<Vec<_>>()})
    } else if p_rc == 2 {
        json!({"available": true, "count": 0, "lines": []})
    } else {
        json!({"available": false, "error": format!("checkupdates rc={p_rc}: {}", p_err.trim())})
    };
    let (a_rc, a_out, _a_err) = cmd_output("paru", &["-Qua"]);
    let aur = if a_rc == 0 {
        json!({"available": true, "count": a_out.lines().filter(|l| !l.trim().is_empty()).count()})
    } else {
        json!({"available": a_rc != 127, "count": serde_json::Value::Null})
    };
    let (f_rc, f_out, f_err) = cmd_output("flatpak", &["remote-ls", "--updates", "--columns=application"]);
    let flatpak = if f_rc == 0 {
        json!({"available": true, "count": f_out.lines().filter(|l| !l.trim().is_empty()).count(), "apps": f_out.lines().take(100).collect::<Vec<_>>()})
    } else {
        json!({"available": false, "error": f_err.trim()})
    };
    json!({
        "ok": true,
        "timestamp_epoch": now_epoch(),
        "note": "Atualizacoes do CachyOS/Arch/AUR/Flatpak. BIOS/EC: somente manual via ASUS EZ Flash.",
        "pacman": pacman,
        "aur": aur,
        "flatpak": flatpak,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn eco_dropins_tem_marcador_e_ordem() {
        let cw = eco_dropin_cardwired("plasmalogin.service");
        assert!(cw.contains(ECO_MARKER));
        assert!(cw.contains("Before=plasmalogin.service display-manager.service"));
        assert!(cw.contains("ExecStartPre=-/usr/bin/udevadm settle --timeout=10"));
        assert!(cw.contains("TimeoutStartSec=25"));
        let cw2 = eco_dropin_cardwired("display-manager.service");
        assert!(cw2.contains("Before=display-manager.service\n"));
        assert!(!cw2.contains("display-manager.service display-manager.service"));
        let dm = eco_dropin_dm();
        assert!(dm.contains(ECO_MARKER));
        assert!(dm.contains("Wants=cardwired.service"));
        assert!(dm.contains("After=cardwired.service"));
    }

    #[test]
    fn eco_profile_unit_roda_antes_do_cardwired() {
        let u = eco_profile_unit_text(Path::new("/usr/local/lib/asustuf-armoury"),
                                      Path::new("/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper"));
        assert!(u.contains(ECO_MARKER));
        assert!(u.contains("Before=cardwired.service display-manager.service"));
        assert!(u.contains("ConditionPathExists=/etc/asustuf-eco-boot.json"));
        assert!(u.contains("eco apply-boot-profile"));
    }

    #[test]
    fn patch_asusd_ron_eco_desliga_flags_e_tuning_quiet_dc() {
        let sample = "(\n    platform_profile_on_battery: Quiet,\n    change_platform_profile_on_battery: true,\n    platform_profile_on_ac: Performance,\n    change_platform_profile_on_ac: true,\n    ac_profile_tunings: {\n        Quiet: (enabled: true, group: {}),\n    },\n    dc_profile_tunings: {\n        Quiet: (\n            enabled: true,\n            group: { PptPl1Spl: 40, NvTempTarget: 85 },\n        ),\n        Balanced: (enabled: false, group: {}),\n    },\n    armoury_settings: { PanelOverdrive: 1 },\n)\n";
        let (patched, info) = patch_asusd_ron_eco(sample);
        assert!(info["errors"].as_array().unwrap().is_empty(), "{info}");
        assert!(info["changed"] == true);
        assert!(patched.contains("change_platform_profile_on_battery: false"));
        assert!(patched.contains("change_platform_profile_on_ac: false"));
        let dc = &patched[patched.find("dc_profile_tunings").unwrap()..];
        let ac = &patched[patched.find("ac_profile_tunings").unwrap()..patched.find("dc_profile_tunings").unwrap()];
        assert!(dc.contains("Quiet: (\n            enabled: false"));
        assert!(ac.contains("Quiet: (enabled: true"));
        // idempotente
        let (patched2, info2) = patch_asusd_ron_eco(&patched);
        assert!(info2["changed"] == false, "{info2}");
        assert_eq!(patched, patched2);
    }

    #[test]
    fn patch_asusd_ron_eco_reporta_erro_sem_bloco() {
        let (p, info) = patch_asusd_ron_eco("(change_platform_profile_on_ac: false,)");
        assert!(p.contains("change_platform_profile_on_ac: false"));
        assert!(!info["errors"].as_array().unwrap().is_empty());
    }

    #[test]
    fn valida_nome_de_unit() {
        assert!(valid_unit_name("plasmalogin.service"));
        assert!(valid_unit_name("sddm.service"));
        assert!(!valid_unit_name("../../etc/passwd"));
        assert!(!valid_unit_name("plasmalogin"));
        assert!(!valid_unit_name("a b.service"));
        assert!(!valid_unit_name("../../x.service"));
    }

    #[test]
    fn parse_mode_json_aceita_modo() {
        assert_eq!(parse_mode_json("{\"mode\": \"integrated\"}").as_deref(), Some("integrated"));
        assert_eq!(parse_mode_json("{\"mode\": \"hybrid\"}").as_deref(), Some("hybrid"));
        assert_eq!(parse_mode_json("{}"), None);
        assert_eq!(parse_mode_json("nao-json"), None);
    }

    #[test]
    fn policy_unit_e_opt_in_e_tem_marcador() {
        let unit = policy_unit_text(Path::new("/usr/local/lib/asustuf-armoury"));
        assert!(unit.contains(POLICY_UNIT_MARKER));
        assert!(unit.contains("ExecStart=/usr/local/lib/asustuf-armoury/bin/asustuf-policy-daemon --root /usr/local/lib/asustuf-armoury"));
        assert!(unit.contains("[Install]"));
        assert!(unit.contains("WantedBy=multi-user.target"));
        let unit_space = policy_unit_text(Path::new("/tmp/root com espaco"));
        assert!(unit_space.contains("WorkingDirectory=\"/tmp/root com espaco\""));
        assert!(unit_space.contains("--root \"/tmp/root com espaco\""));
    }

    #[test]
    fn parse_nvidia_version_de_amostra() {
        let sample = "NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  620.85.02  Release Build  (notroot@)  Thu Dec 24 12:42:33 UTC 2026";
        assert_eq!(parse_nvidia_driver_version(sample).as_deref(), Some("620.85.02"));
        let sample2 = "NVRM version: NVIDIA UNIX x86_64 Kernel Module  550.54.14  Thu Feb 22 01:44:15 UTC 2024";
        assert_eq!(parse_nvidia_driver_version(sample2).as_deref(), Some("550.54.14"));
        assert_eq!(parse_nvidia_driver_version("sem versao aqui"), None);
        assert_eq!(parse_nvidia_driver_version(""), None);
        assert_eq!(parse_nvidia_driver_version("NVRM version: 620.85.02.extra"), None);
    }


    fn facts_fx507vv(cardwire: bool, compat: Value) -> Value {
        json!({
            "model": "ASUS TUF Gaming F15 FX507VV_FX507VV",
            "vendor": "ASUSTeK COMPUTER INC.",
            "gpu": {
                "edp_connectors": [
                    {"connector": "eDP-1", "gpu": "igpu"},
                    {"connector": "eDP-1", "gpu": "dgpu"}
                ],
                "nvidia_driver": "620.85.02"
            },
            "cardwire": {"available": cardwire},
            "cardwire_present": cardwire,
            "asus_attrs": {
                "panel_overdrive": {"current_value": 0},
                "ppt_pl1_spl": {"current_value": 40},
                "ppt_pl2_sppt": {"current_value": 70},
                "nv_dynamic_boost": {"current_value": 25},
                "nv_temp_target": {"current_value": 80}
            },
            "armoury_list": {"ok": false, "attributes": {}},
            "aura_support": {"ok": true, "matched": null},
            "asusd_present": true,
            "services": {"asusd": "active"},
            "asusctl": {"asusd": "active", "fan_curves": {"ok": true}},
            "battery_limit_attr": true,
            "keyboard_rgb": {"ok": true, "available": true},
            "cpu_cores": {"ok": true, "p_total": 6, "e_total": 4},
            "display": {"ok": true, "supports_60hz": true},
            "gamevisual": {"ok": true},
            "kwin_running": true,
            "kscreen_tools": true
        })
    }

    fn compat_ready() -> Value {
        json!({
            "available": true,
            "state": "ready",
            "model_supported": true,
            "display_mux_detected": true,
            "reasons": []
        })
    }

    #[test]
    fn capabilities_fx507vv_mapeia_tudo_que_existe() {
        let caps = capabilities_from_facts(&facts_fx507vv(true, compat_ready()), &compat_ready());
        assert_eq!(caps["is_asus"], true);
        assert_eq!(caps["model_supported"], true);
        assert_eq!(caps["live_mux"], true);
        assert_eq!(caps["display_mux_detected"], true);
        assert_eq!(caps["cardwire"], true);
        assert_eq!(caps["asusd"], true);
        assert_eq!(caps["fan_curves"], true);
        assert_eq!(caps["battery_limit"], true);
        assert_eq!(caps["panel_overdrive"], true);
        assert_eq!(caps["keyboard_rgb"], true);
        assert_eq!(caps["cpu_p_e_cores"], true);
        assert_eq!(caps["gamevisual"], true);
        assert_eq!(caps["display_refresh"], true);
        assert_eq!(caps["manual_mode"], true);

        // Sem compat ready (ex.: ABI do módulo divergente), MUX ao vivo cai
        // mesmo com MUX físico detectado.
        let mut compat_bad = compat_ready();
        compat_bad["available"] = json!(false);
        compat_bad["state"] = json!("nvidia_abi_mismatch");
        let caps_bad = capabilities_from_facts(&facts_fx507vv(true, compat_bad.clone()), &compat_bad);
        assert_eq!(caps_bad["live_mux"], false);
        assert_eq!(caps_bad["display_mux_detected"], true);
    }

    #[test]
    fn capabilities_fa607nuq_bloqueia_mux_e_respeita_cardwire_ausente() {
        // A16 FA607NUQ: não é FX507VV; mesmo que o compat/EDP indique display
        // MUX físico, live_mux deve ser sempre falso. Sem cardwire, Eco some.
        let mut facts = facts_fx507vv(false, compat_ready());
        facts["model"] = json!("ASUS TUF Gaming A16 FA607NUQ_FA607NUQ");
        facts["asus_attrs"] = json!({});
        facts["asusctl"] = json!({"asusd": "active", "fan_curves": {"ok": false}});
        facts["battery_limit_attr"] = json!(false);
        facts["keyboard_rgb"] = json!({"ok": false});
        let compat = json!({
            "available": true,
            "state": "unsupported_model",
            "model_supported": false,
            "display_mux_detected": true,
            "reasons": ["modelo não validado"]
        });
        let caps = capabilities_from_facts(&facts, &compat);
        assert_eq!(caps["is_asus"], true);
        assert_eq!(caps["model_supported"], false);
        assert_eq!(caps["live_mux"], false);
        assert_eq!(caps["cardwire"], false);
        assert_eq!(caps["fan_curves"], false);
        assert_eq!(caps["manual_mode"], false);
        assert_eq!(caps["battery_limit"], false);
        assert_eq!(caps["panel_overdrive"], false);
        assert_eq!(caps["keyboard_rgb"], false);
    }

    #[test]
    fn capabilities_nao_asus_esconde_especificos() {
        let mut facts = facts_fx507vv(true, compat_ready());
        facts["vendor"] = json!("LENOVO");
        facts["model"] = json!("ThinkPad T14 Gen 4");
        let compat = json!({
            "available": false,
            "state": "compat_missing",
            "model_supported": false,
            "display_mux_detected": true,
            "reasons": ["não ASUS"]
        });
        let caps = capabilities_from_facts(&facts, &compat);
        assert_eq!(caps["is_asus"], false);
        assert_eq!(caps["model_supported"], false);
        assert_eq!(caps["live_mux"], false);
        assert_eq!(caps["display_mux_detected"], false);
        for k in ["cardwire", "asusd", "fan_curves", "battery_limit", "panel_overdrive",
                  "keyboard_rgb", "gamevisual", "manual_mode"] {
            assert_eq!(caps[k], false, "campo ASUS {k} deveria ser false em não-ASUS: {caps}");
        }
        // Topologia P/E e taxa de atualização são fatos genéricos do sistema,
        // não capacidades ASUS: continuam derivadas do hardware real.
        assert_eq!(caps["cpu_p_e_cores"], true);
        assert_eq!(caps["display_refresh"], true);
    }

    #[test]
    fn capabilities_aura_e_armoury_list_complementam_sem_promessa_universal() {
        // Sem backend sysfs de RGB, mas modelo presente no mapa Aura instalado
        // e asusd ativo: Aura é reconhecido pela entrada exata do mapa.
        let mut facts = facts_fx507vv(true, compat_ready());
        facts["keyboard_rgb"] = json!({"ok": false, "available": false});
        facts["aura_support"] = json!({
            "ok": true,
            "matched": {"device_name": "FX507VV", "layout_name": "fa506i",
                        "basic_modes": ["Static"], "power_zones": ["Keyboard"]}
        });
        let caps = capabilities_from_facts(&facts, &compat_ready());
        assert_eq!(caps["aura"], true);
        assert_eq!(caps["keyboard_rgb"], true);
        assert_eq!(caps["keyboard_rgb_sysfs"], false);

        // Modelo fora do mapa Aura: não promete Aura; fallback sysfs só vale
        // se o backend real reportar atributo seguro.
        let mut facts2 = facts.clone();
        facts2["aura_support"] = json!({"ok": true, "matched": null});
        let caps2 = capabilities_from_facts(&facts2, &compat_ready());
        assert_eq!(caps2["aura"], false);
        assert_eq!(caps2["keyboard_rgb"], false);
        facts2["keyboard_rgb"] = json!({"ok": true, "available": true});
        let caps3 = capabilities_from_facts(&facts2, &compat_ready());
        assert_eq!(caps3["aura"], false);
        assert_eq!(caps3["keyboard_rgb"], true);

        // `asusctl armoury list` (leitura) complementa sysfs: se o atributo
        // específico aparece na lista real do asusd, ele conta; nome genérico
        // de outro atributo não libera panel_overdrive.
        let mut facts4 = facts_fx507vv(true, compat_ready());
        facts4["asus_attrs"] = json!({});
        facts4["armoury_list"] = json!({
            "ok": true,
            "attributes": {
                "panel_overdrive": {"current": "[0,(1)]"},
                "ppt_pl1_spl": {"current": "28..[115]..135"},
                "ppt_pl2_sppt": {"current": "28..[135]..135"},
                "nv_dynamic_boost": {"current": "5..[25]..25"},
                "nv_temp_target": {"current": "75..[87]..87"}
            }
        });
        let caps4 = capabilities_from_facts(&facts4, &compat_ready());
        assert_eq!(caps4["panel_overdrive"], true);
        assert_eq!(caps4["manual_mode"], true);

        facts4["armoury_list"] = json!({"ok": true, "attributes": {"charge_mode": {"current": "[0,(1)]"}}});
        let caps5 = capabilities_from_facts(&facts4, &compat_ready());
        assert_eq!(caps5["panel_overdrive"], false);
        assert_eq!(caps5["manual_mode"], false);
    }

    #[test]
    fn base64_e_icone_data_uri() {
        assert_eq!(base64_encode(b""), "");
        assert_eq!(base64_encode(b"f"), "Zg==");
        assert_eq!(base64_encode(b"fo"), "Zm8=");
        assert_eq!(base64_encode(b"foo"), "Zm9v");
        assert_eq!(base64_encode(&[0xff, 0xfe, 0xfd]), "//79");
        let dir = env::temp_dir().join(format!("asustuf-icon-test-{}", std::process::id()));
        let _ = fs::create_dir_all(&dir);
        let icon = dir.join("capa.jpg");
        fs::write(&icon, b"fake-jpg").unwrap();
        let obj = json!({"id": "x", "name": "X", "icon": icon.to_string_lossy()}).as_object().unwrap().clone();
        let with = game_with_icon_data(&obj);
        assert_eq!(with["icon"], "data:image/jpeg;base64,ZmFrZS1qcGc=");
        assert_eq!(with["icon_path"], icon.to_string_lossy().as_ref());
        let _ = fs::remove_dir_all(&dir);
    }
}
