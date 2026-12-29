//! Listagem e encerramento seguro de processos para a UI do TUF Control.
//!
//! Decisões importantes:
//! - tudo usa apenas `std` + `serde_json::Value`; nada de libc ou crates extras;
//! - o UID do chamador é o UID **real** (primeiro campo de `Uid:` em
//!   `/proc/self/status`). `memory_processes` e `kill_processes` só aceitam
//!   processos com esse mesmo UID real; `gpu_processes` mostra todos, com
//!   `uid`/`user`, porque a validação de UID é feita na hora de encerrar;
//! - `is_critical` protege os processos essenciais da sessão/sistema e também
//!   os shells `bash`, `zsh` e `fish`. A decisão de marcar shells como críticos
//!   é deliberadamente conservadora: encerrar o shell que hospeda o terminal
//!   da sessão (ou um shell pai de um aplicativo gráfico) derruba a janela e
//!   pode levar junto processos filhos. O custo é que o usuário não consegue
//!   parar um shell por esta via; para isso ele pode fechar o terminal;
//! - `kill_processes` não eleva privilégio nem usa shell: envia `SIGTERM` pelo
//!   utilitário `kill` e não espera o processo alvo terminar;
//! - no `memory_processes`, `count` e `rss_total_mb` refletem a lista
//!   devolvida, ou seja, depois do corte em 80 processos;
//! - no `gpu_processes`, `nvidia-smi` fornece a memória de GPU dos aplicativos
//!   de computação; a varredura de `/proc/<pid>/fd` acrescenta processos que
//!   seguram `/dev/nvidia*` sem aparecer naquela consulta. Os dois conjuntos
//!   são unidos por PID: `name`/`user`/`uid`/`rss`/`cmd` vêm de `/proc` quando
//!   legíveis, e `gpu_memory_mb` vem do `nvidia-smi` (ou é `null` para os
//!   processos encontrados só por fd). Se o `/proc` de um PID do `nvidia-smi`
//!   não estiver legível, o nome do `nvidia-smi` é usado como fallback.
//!
//! A lista de processos em memória exclui apenas o PID atual e threads de
//! kernel (`cmdline` vazio); ancestrais não são rastreados, pois os essenciais
//! estão em `CRITICAL_NAMES` (em especial o shell pai).

use serde_json::{json, Value};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::path::Path;
use std::process::Command;

const MAX_MEMORY_PROCESSES: usize = 80;
const MAX_CMD_CHARS: usize = 180;
const FRIENDLY_NVIDIA_ERROR: &str = "Placa NVIDIA indisponível ou em economia";

/// Processos que a UI nunca deve encerrar. Os shells estão incluídos de
/// propósito (ver comentário no topo do módulo).
const CRITICAL_NAMES: &[&str] = &[
    "kwin_wayland",
    "kwin_x11",
    "plasmashell",
    "plasma_session",
    "systemd",
    "systemd-user",
    "dbus-daemon",
    "dbus-broker",
    "pipewire",
    "wireplumber",
    "Xwayland",
    "ksmserver",
    "kded5",
    "kded6",
    "polkit-kde-authentication-agent-1",
    "xdg-desktop-portal",
    "xdg-desktop-portal-kde",
    "ssh-agent",
    "gpg-agent",
    "asustufd",
    "asustuf-helper",
    "asustuf-control",
    "bash",
    "zsh",
    "fish",
];

/// `true` se o processo for essencial e não puder ser encerrado pela UI.
///
/// Aceita o nome curto de `/proc/<pid>/status` (`comm`, limitado a 15 bytes
/// pelo kernel) ou um caminho/basename. Nomes longos da lista são reconhecidos
/// também pela forma truncada em 15 bytes, como `polkit-kde-auth` e
/// `xdg-desktop-por`, que é o que aparece de fato em `/proc/<pid>/status`.
fn is_critical(name: &str) -> bool {
    let trimmed = name.trim().trim_start_matches('-');
    let base = trimmed.rsplit('/').next().unwrap_or(trimmed);
    let base = base.trim_start_matches('-');
    if base.is_empty() {
        return false;
    }
    let bytes = base.as_bytes();
    CRITICAL_NAMES.iter().any(|critical| {
        *critical == base
            || (bytes.len() == 15
                && critical.len() > 15
                && critical.as_bytes().starts_with(bytes))
    })
}

#[derive(Debug, Default, PartialEq, Eq)]
struct ProcStatus {
    name: String,
    uid: Option<u32>,
    rss_kb: Option<u64>,
}

/// Lê apenas os campos usados de `/proc/<pid>/status`. Campos ausentes ou
/// malformados viram `None`/string vazia, sem panic.
fn parse_proc_status(text: &str) -> ProcStatus {
    let mut status = ProcStatus::default();
    for line in text.lines() {
        if let Some(rest) = line.strip_prefix("Name:") {
            status.name = rest.trim().to_string();
        } else if let Some(rest) = line.strip_prefix("Uid:") {
            status.uid = rest
                .split_whitespace()
                .next()
                .and_then(|v| v.parse::<u32>().ok());
        } else if let Some(rest) = line.strip_prefix("VmRSS:") {
            status.rss_kb = rest
                .split_whitespace()
                .next()
                .and_then(|v| v.parse::<u64>().ok());
        }
    }
    status
}

/// UID real do processo atual, lido de `/proc/self/status`.
fn current_uid() -> Option<u32> {
    let text = fs::read_to_string("/proc/self/status").ok()?;
    parse_proc_status(&text).uid
}

/// Nome de diretório numérico de `/proc`; rejeita vazio, sinal, espaço etc.
fn parse_pid_name(name: &str) -> Option<i64> {
    if name.is_empty() || !name.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let pid = name.parse::<i64>().ok()?;
    (pid > 0).then_some(pid)
}

fn truncate_chars(s: &str, max_chars: usize) -> String {
    match s.char_indices().nth(max_chars) {
        Some((idx, _)) => s[..idx].to_string(),
        None => s.to_string(),
    }
}

/// Junta `cmdline` (NUL vira espaço), remove espaços nas pontas e trunca em
/// 180 caracteres Unicode (nunca corta um caractere UTF-8 no meio).
fn format_cmdline(bytes: &[u8]) -> String {
    let joined = String::from_utf8_lossy(bytes).replace('\0', " ");
    truncate_chars(joined.trim(), MAX_CMD_CHARS)
}

/// Usuário a partir do primeiro token do cmdline, usado só como fallback
/// quando `Name:` está ausente.
fn fallback_name_from_cmd(cmd: &str) -> String {
    let argv0 = cmd.split_whitespace().next().unwrap_or("");
    let base = argv0.rsplit('/').next().unwrap_or(argv0);
    let base = base.trim_start_matches('-');
    if base.is_empty() {
        "desconhecido".to_string()
    } else {
        base.to_string()
    }
}

fn parse_passwd(text: &str) -> HashMap<u32, String> {
    let mut users = HashMap::new();
    for line in text.lines() {
        let mut fields = line.split(':');
        let Some(name) = fields.next() else { continue };
        let _password = fields.next();
        let Some(uid) = fields.next().and_then(|v| v.parse::<u32>().ok()) else {
            continue;
        };
        if !name.is_empty() {
            users.entry(uid).or_insert_with(|| name.to_string());
        }
    }
    users
}

fn load_users() -> HashMap<u32, String> {
    fs::read_to_string("/etc/passwd")
        .map(|text| parse_passwd(&text))
        .unwrap_or_default()
}

/// Nome do usuário para o UID. Sem entrada em `/etc/passwd`, usa o próprio
/// número; UID ausente vira `"desconhecido"`.
fn user_for_uid(uid: Option<u32>, users: &HashMap<u32, String>) -> String {
    match uid {
        Some(uid) => users.get(&uid).cloned().unwrap_or_else(|| uid.to_string()),
        None => "desconhecido".to_string(),
    }
}

#[derive(Debug, Clone)]
struct ProcData {
    name: String,
    uid: Option<u32>,
    rss_kb: Option<u64>,
    cmd: String,
}

/// Lê status e cmdline de um PID. `None` se o status não puder ser lido;
/// cmdline ilegível vira string vazia (tratada como thread de kernel ou
/// processo sem linha de comando). Nenhum erro de permissão gera panic.
fn read_proc_data(proc_root: &Path, pid: i64) -> Option<ProcData> {
    let base = proc_root.join(pid.to_string());
    let status_text = fs::read_to_string(base.join("status")).ok()?;
    let status = parse_proc_status(&status_text);
    let cmd = fs::read(base.join("cmdline"))
        .ok()
        .map(|bytes| format_cmdline(&bytes))
        .unwrap_or_default();
    Some(ProcData {
        name: status.name,
        uid: status.uid,
        rss_kb: status.rss_kb,
        cmd,
    })
}

fn resolved_proc_name(data: &ProcData) -> String {
    let name = data.name.trim();
    if name.is_empty() {
        fallback_name_from_cmd(&data.cmd)
    } else {
        name.to_string()
    }
}

fn rss_kb_to_mb(rss_kb: u64) -> f64 {
    ((rss_kb as f64 / 1024.0) * 10.0).round() / 10.0
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct MemoryRow {
    pid: i64,
    name: String,
    user: String,
    uid: u32,
    rss_kb: u64,
    cmd: String,
    critical: bool,
}

impl MemoryRow {
    fn to_json(&self) -> Value {
        json!({
            "pid": self.pid,
            "name": self.name,
            "user": self.user,
            "uid": self.uid,
            "rss_kb": self.rss_kb,
            "rss_mb": rss_kb_to_mb(self.rss_kb),
            "critical": self.critical,
            "cmd": self.cmd,
        })
    }
}

fn sort_memory_rows(rows: &mut [MemoryRow]) {
    rows.sort_by(|a, b| b.rss_kb.cmp(&a.rss_kb).then_with(|| a.pid.cmp(&b.pid)));
}

fn collect_memory_rows(
    proc_root: &Path,
    current_uid: u32,
    current_pid: i64,
    users: &HashMap<u32, String>,
) -> Vec<MemoryRow> {
    let mut rows = Vec::new();
    let Ok(entries) = fs::read_dir(proc_root) else {
        return rows;
    };
    for entry in entries.flatten() {
        let file_name = entry.file_name();
        let Some(pid) = file_name.to_str().and_then(parse_pid_name) else {
            continue;
        };
        if pid == current_pid {
            continue;
        }
        let Some(data) = read_proc_data(proc_root, pid) else {
            continue;
        };
        let Some(uid) = data.uid else { continue };
        if uid != current_uid || data.cmd.is_empty() {
            continue;
        }
        let Some(rss_kb) = data.rss_kb else { continue };
        let name = resolved_proc_name(&data);
        let critical = is_critical(&name);
        rows.push(MemoryRow {
            pid,
            user: user_for_uid(Some(uid), users),
            name,
            uid,
            rss_kb,
            cmd: data.cmd,
            critical,
        });
    }
    rows
}

fn memory_processes_value(mut rows: Vec<MemoryRow>) -> Value {
    sort_memory_rows(&mut rows);
    rows.truncate(MAX_MEMORY_PROCESSES);
    let count = rows.len();
    let total_kb = rows
        .iter()
        .fold(0u64, |acc, row| acc.saturating_add(row.rss_kb));
    let processes: Vec<Value> = rows.iter().map(MemoryRow::to_json).collect();
    json!({
        "ok": true,
        "processes": processes,
        "count": count,
        "rss_total_mb": rss_kb_to_mb(total_kb),
    })
}

/// Lista os processos do usuário atual ordenados por RSS decrescente.
///
/// Inclui apenas processos cujo UID real seja igual ao UID real do chamador,
/// exclui o PID atual e threads de kernel (`cmdline` vazio), marca os
/// essenciais com `critical: true` e limita o resultado aos 80 maiores.
/// `count` e `rss_total_mb` descrevem a lista já limitada. Em falha
/// catastrófica (não conseguir ler o próprio UID), devolve `ok: false`.
pub fn memory_processes() -> Value {
    let Some(uid) = current_uid() else {
        return json!({
            "ok": false,
            "error": "Não foi possível ler o UID atual em /proc/self/status.",
            "processes": [],
            "count": 0,
            "rss_total_mb": 0.0,
        });
    };
    let users = load_users();
    let current_pid = std::process::id() as i64;
    let rows = collect_memory_rows(Path::new("/proc"), uid, current_pid, &users);
    memory_processes_value(rows)
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct NvidiaProc {
    pid: i64,
    process_name: String,
    gpu_memory_mb: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct NvAggregate {
    process_name: String,
    gpu_memory_mb: Option<u64>,
}

fn parse_gpu_memory_mb(raw: &str) -> Option<u64> {
    let value = raw.trim().trim_matches('"').trim();
    if value.is_empty()
        || value.eq_ignore_ascii_case("n/a")
        || value.eq_ignore_ascii_case("[n/a]")
    {
        return None;
    }
    let token = value.split_whitespace().next().unwrap_or("");
    if let Ok(mb) = token.parse::<u64>() {
        return Some(mb);
    }
    token
        .parse::<f64>()
        .ok()
        .filter(|mb| mb.is_finite() && *mb >= 0.0)
        .map(|mb| mb.round() as u64)
}

/// Interpreta a saída CSV de
/// `nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader,nounits`.
/// Linhas vazias, cabeçalho, PID inválido/não positivo e nome vazio são
/// ignorados. Memória ausente ou `[N/A]` vira `None`, sem descartar o PID.
fn parse_nvidia_smi_output(output: &str) -> Vec<NvidiaProc> {
    let mut processes = Vec::new();
    for line in output.lines() {
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        let parts: Vec<&str> = line.split(',').collect();
        if parts.len() < 3 {
            continue;
        }
        let Ok(pid) = parts[0].trim().trim_matches('"').parse::<i64>() else {
            continue;
        };
        if pid <= 0 {
            continue;
        }
        let gpu_memory_mb = parse_gpu_memory_mb(parts[parts.len() - 1]);
        // O nome pode conter vírgulas; a memória é sempre o último campo.
        let name = parts[1..parts.len() - 1].join(",");
        let name = name.trim().trim_matches('"').trim();
        if name.is_empty() {
            continue;
        }
        processes.push(NvidiaProc {
            pid,
            process_name: name.to_string(),
            gpu_memory_mb,
        });
    }
    processes
}

fn fallback_nvidia_name(raw: &str) -> String {
    let cleaned = raw.trim().trim_matches('"').trim();
    let base = cleaned.rsplit('/').next().unwrap_or(cleaned).trim();
    if base.is_empty() {
        "desconhecido".to_string()
    } else {
        base.to_string()
    }
}

fn is_nvidia_smi_process(name: &str, cmd: &str) -> bool {
    let name = name.trim().trim_matches('"').trim_start_matches('-');
    if !name.is_empty() {
        let base = name.rsplit('/').next().unwrap_or(name).trim();
        if base == "nvidia-smi" {
            return true;
        }
    }
    let argv0 = cmd.split_whitespace().next().unwrap_or("").trim_matches('"');
    let base = argv0.rsplit('/').next().unwrap_or(argv0);
    base == "nvidia-smi"
}

/// Agrupa por PID, descartando o processo atual e comandos `nvidia-smi`.
/// Se o mesmo PID aparecer em mais de uma linha (por exemplo, em duas GPUs),
/// as memórias são somadas.
fn aggregate_nvidia_procs(
    entries: &[NvidiaProc],
    current_pid: i64,
) -> BTreeMap<i64, NvAggregate> {
    let mut map: BTreeMap<i64, NvAggregate> = BTreeMap::new();
    for entry in entries {
        if entry.pid <= 0 || entry.pid == current_pid {
            continue;
        }
        if is_nvidia_smi_process(&entry.process_name, "") {
            continue;
        }
        let agg = map.entry(entry.pid).or_insert_with(|| NvAggregate {
            process_name: entry.process_name.clone(),
            gpu_memory_mb: None,
        });
        if agg.process_name.trim().is_empty() && !entry.process_name.trim().is_empty() {
            agg.process_name = entry.process_name.clone();
        }
        agg.gpu_memory_mb = match (agg.gpu_memory_mb, entry.gpu_memory_mb) {
            (Some(a), Some(b)) => Some(a.saturating_add(b)),
            (Some(a), None) => Some(a),
            (None, Some(b)) => Some(b),
            (None, None) => None,
        };
    }
    map
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct GpuRow {
    pid: i64,
    name: String,
    user: String,
    uid: Option<u32>,
    rss_kb: u64,
    gpu_memory_mb: Option<u64>,
    cmd: String,
    critical: bool,
}

impl GpuRow {
    fn to_json(&self) -> Value {
        json!({
            "pid": self.pid,
            "name": self.name,
            "user": self.user,
            "uid": self.uid,
            "rss_mb": rss_kb_to_mb(self.rss_kb),
            "gpu_memory_mb": self.gpu_memory_mb,
            "cmd": self.cmd,
            "critical": self.critical,
        })
    }
}

fn build_gpu_row(
    pid: i64,
    data: Option<ProcData>,
    nv: Option<&NvAggregate>,
    users: &HashMap<u32, String>,
) -> GpuRow {
    let proc_name = data.as_ref().and_then(|d| {
        let name = d.name.trim();
        if name.is_empty() {
            None
        } else {
            Some(name.to_string())
        }
    });
    let cmd = data.as_ref().map(|d| d.cmd.clone()).unwrap_or_default();
    let nv_name = nv
        .map(|agg| fallback_nvidia_name(&agg.process_name))
        .filter(|name| name != "desconhecido");
    let cmd_name = fallback_name_from_cmd(&cmd);
    let name = match proc_name {
        Some(name) => name,
        None => match nv_name {
            Some(name) => name,
            None if cmd_name != "desconhecido" => cmd_name,
            None => "desconhecido".to_string(),
        },
    };
    let uid = data.as_ref().and_then(|d| d.uid);
    let rss_kb = data.as_ref().and_then(|d| d.rss_kb).unwrap_or(0);
    let gpu_memory_mb = nv.and_then(|agg| agg.gpu_memory_mb);
    let critical = is_critical(&name);
    GpuRow {
        pid,
        name,
        user: user_for_uid(uid, users),
        uid,
        rss_kb,
        gpu_memory_mb,
        cmd,
        critical,
    }
}

/// `true` se algum fd do PID apontar para um alvo que começa com `/dev/nvidia`.
/// Inclui `nvidiactl`, `nvidia0`, `nvidia-uvm`, `nvidia-modeset`, etc.
fn pid_has_nvidia_fd(proc_root: &Path, pid: i64) -> bool {
    let fd_dir = proc_root.join(pid.to_string()).join("fd");
    let Ok(entries) = fs::read_dir(fd_dir) else {
        return false;
    };
    for entry in entries.flatten() {
        if let Ok(target) = fs::read_link(entry.path()) {
            if target.to_string_lossy().starts_with("/dev/nvidia") {
                return true;
            }
        }
    }
    false
}

/// Une, por PID, os processos do `nvidia-smi` e os que têm fd `/dev/nvidia*`.
/// Dados do `nvidia-smi` têm prioridade para presença e `gpu_memory_mb`; o
/// `/proc` enriquece com nome, UID, RSS e cmdline. PIDs listados pelo
/// `nvidia-smi` mas sem `/proc` legível continuam na lista com fallbacks.
fn collect_gpu_rows(
    proc_root: &Path,
    current_pid: i64,
    nv_entries: &[NvidiaProc],
    users: &HashMap<u32, String>,
) -> Vec<GpuRow> {
    let mut nv_by_pid = aggregate_nvidia_procs(nv_entries, current_pid);
    let mut rows = Vec::new();
    if let Ok(entries) = fs::read_dir(proc_root) {
        for entry in entries.flatten() {
            let file_name = entry.file_name();
            let Some(pid) = file_name.to_str().and_then(parse_pid_name) else {
                continue;
            };
            if pid == current_pid {
                continue;
            }
            let Some(data) = read_proc_data(proc_root, pid) else {
                // Se o nvidia-smi listou este PID, ele entra no fallback abaixo.
                continue;
            };
            let display_name = resolved_proc_name(&data);
            if is_nvidia_smi_process(&display_name, &data.cmd)
                || is_nvidia_smi_process(&data.name, &data.cmd)
            {
                nv_by_pid.remove(&pid);
                continue;
            }
            if let Some(agg) = nv_by_pid.remove(&pid) {
                rows.push(build_gpu_row(pid, Some(data), Some(&agg), users));
            } else if pid_has_nvidia_fd(proc_root, pid) {
                rows.push(build_gpu_row(pid, Some(data), None, users));
            }
        }
    }
    for (pid, agg) in nv_by_pid {
        if is_nvidia_smi_process(&agg.process_name, "") {
            continue;
        }
        rows.push(build_gpu_row(pid, None, Some(&agg), users));
    }
    rows
}

/// Maior `gpu_memory_mb` primeiro; processos sem memória de GPU (`null`) vêm
/// depois, ordenados por RSS decrescente e, por fim, por PID crescente.
fn sort_gpu_rows(rows: &mut [GpuRow]) {
    rows.sort_by(|a, b| {
        b.gpu_memory_mb
            .cmp(&a.gpu_memory_mb)
            .then_with(|| b.rss_kb.cmp(&a.rss_kb))
            .then_with(|| a.pid.cmp(&b.pid))
    });
}

/// Executa a consulta sem shell e sem timeout (decisão deliberada: em D3cold
/// o comando pode demorar; quem chama decide se/quando consultar).
fn query_nvidia_smi() -> (bool, String) {
    let output = Command::new("nvidia-smi")
        .arg("--query-compute-apps=pid,process_name,used_memory")
        .arg("--format=csv,noheader,nounits")
        .env("LC_ALL", "C")
        .output();
    match output {
        Ok(out) => (
            out.status.success(),
            String::from_utf8_lossy(&out.stdout).to_string(),
        ),
        Err(_) => (false, String::new()),
    }
}

/// Lista processos usando a GPU NVIDIA.
///
/// Combina `nvidia-smi --query-compute-apps` com a varredura de
/// `/proc/<pid>/fd/*` procurando links para `/dev/nvidia*`. Mostra processos
/// de qualquer UID (com `uid`/`user`), exceto o processo atual e comandos
/// `nvidia-smi`. Se o `nvidia-smi` falhar e nada for encontrado, devolve
/// `available: false` e um erro amigável; se o `nvidia-smi` falhar mas houver
/// processos com fd de GPU, a lista ainda é retornada com `available: true`.
pub fn gpu_processes() -> Value {
    let (nvidia_ok, stdout) = query_nvidia_smi();
    let nv_entries = if nvidia_ok {
        parse_nvidia_smi_output(&stdout)
    } else {
        Vec::new()
    };
    let users = load_users();
    let current_pid = std::process::id() as i64;
    let mut rows = collect_gpu_rows(Path::new("/proc"), current_pid, &nv_entries, &users);
    sort_gpu_rows(&mut rows);
    let available = nvidia_ok || !rows.is_empty();
    let error = if available {
        Value::Null
    } else {
        Value::String(FRIENDLY_NVIDIA_ERROR.to_string())
    };
    let processes: Vec<Value> = rows.iter().map(GpuRow::to_json).collect();
    json!({
        "ok": true,
        "available": available,
        "processes": processes,
        "error": error,
    })
}

/// Envia `SIGTERM` aos PIDs permitidos, sem shell e sem esperar o alvo
/// terminar. Para cada PID (duplicatas são avaliadas uma única vez):
/// - PID <= 0, inexistente, de outro UID real, o próprio processo atual ou
///   com nome em `is_critical` é recusado;
/// - caso contrário, executa `kill -TERM <pid>` via `std::process::Command`.
///
/// `results` traz um objeto por PID avaliado (inclusive os recusados);
/// `skipped` é a lista de PIDs que não foram encerrados (recusados ou com
/// falha no `kill`), e `killed` é a contagem de SIGTERM enviados com sucesso.
/// `ok` é `true` somente se ao menos um processo recebeu SIGTERM; se nenhum
/// pôde ser encerrado, `ok` é `false` e há um `error` legível.
pub fn kill_processes(pids: &[i64]) -> Value {
    if pids.is_empty() {
        return json!({
            "ok": false,
            "error": "Nenhum PID informado.",
            "results": [],
            "killed": 0,
            "skipped": [],
        });
    }
    let Some(uid) = current_uid() else {
        return json!({
            "ok": false,
            "error": "Não foi possível determinar o UID atual em /proc/self/status.",
            "results": [],
            "killed": 0,
            "skipped": pids,
        });
    };
    let self_pid = std::process::id() as i64;
    let mut seen: HashSet<i64> = HashSet::new();
    let mut results: Vec<Value> = Vec::new();
    let mut skipped: Vec<i64> = Vec::new();
    let mut killed: i64 = 0;

    for &pid in pids {
        if !seen.insert(pid) {
            continue;
        }
        let mut ok = false;
        let mut name = String::new();
        let reason;

        if pid <= 0 {
            reason = "PID inválido (deve ser um inteiro maior que zero)".to_string();
        } else if let Some(data) = read_proc_data(Path::new("/proc"), pid) {
            name = resolved_proc_name(&data);
            if pid == self_pid {
                reason = "é o próprio processo atual".to_string();
            } else if data.uid.is_none() {
                reason = "não foi possível determinar o UID do processo".to_string();
            } else if data.uid != Some(uid) {
                reason = format!(
                    "pertence a outro usuário (uid {}; atual {uid})",
                    data.uid.unwrap_or_default()
                );
            } else if is_critical(&name) {
                reason = "processo crítico da sessão/sistema; não pode ser encerrado".to_string();
            } else {
                let sent = Command::new("kill")
                    .arg("-TERM")
                    .arg(pid.to_string())
                    .output();
                match sent {
                    Ok(out) if out.status.success() => {
                        ok = true;
                        reason = "SIGTERM enviado".to_string();
                    }
                    Ok(out) => {
                        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_string();
                        reason = if stderr.is_empty() {
                            format!(
                                "kill retornou código {}",
                                out.status
                                    .code()
                                    .map(|c| c.to_string())
                                    .unwrap_or_else(|| "desconhecido".to_string())
                            )
                        } else {
                            format!("falha ao enviar SIGTERM: {stderr}")
                        };
                    }
                    Err(err) => {
                        reason = format!("não foi possível executar kill: {err}");
                    }
                }
            }
        } else {
            reason = "PID não existe ou já foi encerrado".to_string();
        }

        if ok {
            killed += 1;
        } else {
            skipped.push(pid);
        }
        results.push(json!({
            "pid": pid,
            "ok": ok,
            "name": name,
            "reason": reason,
        }));
    }

    let mut value = json!({
        "ok": killed > 0,
        "results": results,
        "killed": killed,
        "skipped": skipped,
    });
    if killed == 0 {
        let total_failed = value["results"].as_array().map(|r| r.len()).unwrap_or(0);
        let details: Vec<String> = value["results"]
            .as_array()
            .into_iter()
            .flatten()
            .take(4)
            .filter_map(|r| {
                let pid = r["pid"].as_i64()?;
                let reason = r["reason"].as_str().unwrap_or("motivo desconhecido");
                Some(format!("PID {pid}: {reason}"))
            })
            .collect();
        let suffix = if total_failed > 4 { "…" } else { "" };
        let message = format!(
            "Nenhum processo pôde ser encerrado — {}{}",
            details.join("; "),
            suffix
        );
        value["error"] = Value::String(message);
    }
    value
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::{Path, PathBuf};
    use std::time::{SystemTime, UNIX_EPOCH};

    struct TempRoot(PathBuf);

    impl TempRoot {
        fn new(label: &str) -> Self {
            let nanos = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map(|d| d.as_nanos())
                .unwrap_or(0);
            let path = std::env::temp_dir().join(format!(
                "asustuf-processes-{}-{}-{nanos}",
                std::process::id(),
                label
            ));
            let _ = fs::remove_dir_all(&path);
            fs::create_dir_all(&path).expect("criar diretório temporário");
            Self(path)
        }

        fn path(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for TempRoot {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn write_fake_proc(
        root: &Path,
        pid: i64,
        name: &str,
        uid: u32,
        rss_kb: Option<u64>,
        cmdline: &[u8],
    ) {
        let dir = root.join(pid.to_string());
        fs::create_dir_all(dir.join("fd")).expect("criar falso /proc/<pid>");
        let mut status = format!("Name:\t{name}\nUid:\t{uid}\t{uid}\t{uid}\t{uid}\n");
        if let Some(kb) = rss_kb {
            status.push_str(&format!("VmRSS:\t{kb} kB\n"));
        }
        fs::write(dir.join("status"), status).expect("escrever status");
        fs::write(dir.join("cmdline"), cmdline).expect("escrever cmdline");
    }

    fn add_fd_link(root: &Path, pid: i64, fd: u32, target: &str) {
        let fd_dir = root.join(pid.to_string()).join("fd");
        fs::create_dir_all(&fd_dir).expect("criar fd");
        std::os::unix::fs::symlink(target, fd_dir.join(fd.to_string())).expect("criar symlink");
    }

    fn users_fake() -> HashMap<u32, String> {
        HashMap::from([
            (0, "root".to_string()),
            (1000, "turie".to_string()),
            (1001, "outro".to_string()),
        ])
    }

    #[test]
    fn is_critical_protege_sistema_sessao_e_shells() {
        for name in CRITICAL_NAMES {
            assert!(is_critical(name), "deveria ser crítico: {name}");
        }
        for shell in ["bash", "zsh", "fish", "-bash", "/bin/zsh"] {
            assert!(is_critical(shell), "shell deveria ser crítico: {shell}");
        }
        // Nomes de comm truncados pelo kernel em 15 bytes.
        assert!(is_critical("polkit-kde-auth"));
        assert!(is_critical("xdg-desktop-por"));
        assert!(is_critical("/usr/bin/kwin_wayland"));

        for name in ["firefox", "python3", "bashful", "systemd-analyze", "", "   "] {
            assert!(!is_critical(name), "não deveria ser crítico: {name:?}");
        }
    }

    #[test]
    fn parse_proc_status_le_campos_e_tolera_ausencias() {
        let sample = "Name:\tfirefox\nUmask:\t0022\nUid:\t1000\t1000\t1000\t1000\nVmRSS:\t  12345 kB\n";
        let status = parse_proc_status(sample);
        assert_eq!(status.name, "firefox");
        assert_eq!(status.uid, Some(1000));
        assert_eq!(status.rss_kb, Some(12345));

        let empty = parse_proc_status("Name:\nUid:\ttexto\nVmRSS:\tN/A kB\n");
        assert_eq!(empty.name, "");
        assert_eq!(empty.uid, None);
        assert_eq!(empty.rss_kb, None);
    }

    #[test]
    fn formata_cmdline_com_nulos_e_limita_180_chars() {
        let bytes = b"/usr/bin/app\0--flag\0valor com espaco\0";
        assert_eq!(format_cmdline(bytes), "/usr/bin/app --flag valor com espaco");
        assert_eq!(format_cmdline(b""), "");
        assert_eq!(format_cmdline(b"\0\0"), "");

        let long = format!("/usr/bin/app\0{}", "x".repeat(300));
        let formatted = format_cmdline(long.as_bytes());
        assert_eq!(formatted.chars().count(), 180);
        assert!(formatted.starts_with("/usr/bin/app "));

        let unicode = format!("/app\0{}", "é".repeat(300));
        let formatted_unicode = format_cmdline(unicode.as_bytes());
        assert_eq!(formatted_unicode.chars().count(), 180);
        assert!(formatted_unicode.starts_with("/app "));

        // UTF-8 inválido não entra em panic; vira caractere de substituição.
        let lossy = format_cmdline(b"app\0\xff");
        assert!(lossy.starts_with("app "));
    }

    #[test]
    fn parse_nvidia_smi_output_le_csv_e_ignora_linhas_ruins() {
        let output = "\
\r\n\
1234, /usr/lib/firefox/firefox, 256\r\n\
 42 , python3 , 0 \n\
77, /opt/My App/app, [N/A]\n\
88, \"/usr/bin/a,b\", 94\n\
100, proc, notanumber\n\
abc, bad, 10\n\
0, zero, 10\n\
-5, neg, 10\n\
12, only-name\n\
99, , 10\n\
pid, process_name, used_memory\n\
\n";
        let parsed = parse_nvidia_smi_output(output);
        assert_eq!(
            parsed,
            vec![
                NvidiaProc {
                    pid: 1234,
                    process_name: "/usr/lib/firefox/firefox".into(),
                    gpu_memory_mb: Some(256),
                },
                NvidiaProc {
                    pid: 42,
                    process_name: "python3".into(),
                    gpu_memory_mb: Some(0),
                },
                NvidiaProc {
                    pid: 77,
                    process_name: "/opt/My App/app".into(),
                    gpu_memory_mb: None,
                },
                NvidiaProc {
                    pid: 88,
                    process_name: "/usr/bin/a,b".into(),
                    gpu_memory_mb: Some(94),
                },
                NvidiaProc {
                    pid: 100,
                    process_name: "proc".into(),
                    gpu_memory_mb: None,
                },
            ]
        );
    }

    #[test]
    fn agrega_nvidia_por_pid_soma_memoria_e_filtra_descartaveis() {
        let self_pid = 9999;
        let entries = vec![
            NvidiaProc {
                pid: 10,
                process_name: "/usr/lib/firefox/firefox".into(),
                gpu_memory_mb: Some(94),
            },
            NvidiaProc {
                pid: 10,
                process_name: "/usr/lib/firefox/firefox".into(),
                gpu_memory_mb: Some(6),
            },
            NvidiaProc {
                pid: 11,
                process_name: "/opt/app".into(),
                gpu_memory_mb: None,
            },
            NvidiaProc {
                pid: 12,
                process_name: "/usr/bin/nvidia-smi".into(),
                gpu_memory_mb: Some(1),
            },
            NvidiaProc {
                pid: 0,
                process_name: "zero".into(),
                gpu_memory_mb: Some(5),
            },
            NvidiaProc {
                pid: self_pid,
                process_name: "/usr/bin/eu".into(),
                gpu_memory_mb: Some(5),
            },
        ];
        let agg = aggregate_nvidia_procs(&entries, self_pid);
        assert_eq!(agg.len(), 2);
        assert_eq!(agg[&10].gpu_memory_mb, Some(100));
        assert_eq!(agg[&10].process_name, "/usr/lib/firefox/firefox");
        assert_eq!(agg[&11].gpu_memory_mb, None);
        assert!(!agg.contains_key(&12));
        assert!(!agg.contains_key(&0));
    }

    #[test]
    fn formata_memoria_em_mb_e_ordena_por_rss_com_limite_de_80() {
        assert!((rss_kb_to_mb(0) - 0.0).abs() < 1e-9);
        assert!((rss_kb_to_mb(12345) - 12.1).abs() < 1e-9);
        assert!((rss_kb_to_mb(1024) - 1.0).abs() < 1e-9);

        let rows: Vec<MemoryRow> = (0..90)
            .map(|i| MemoryRow {
                pid: 1000 + i,
                name: format!("proc-{i}"),
                user: "turie".into(),
                uid: 1000,
                rss_kb: (i as u64 + 1) * 1024,
                cmd: format!("/usr/bin/proc-{i} --flag"),
                critical: false,
            })
            .collect();
        let value = memory_processes_value(rows);
        assert_eq!(value["ok"], true);
        assert_eq!(value["count"], 80);
        assert_eq!(value["rss_total_mb"].as_f64(), Some(4040.0));

        let processes = value["processes"].as_array().expect("array de processos");
        assert_eq!(processes.len(), 80);
        assert_eq!(processes[0]["pid"], 1089);
        assert_eq!(processes[0]["rss_kb"], 90 * 1024);
        assert_eq!(processes[0]["rss_mb"].as_f64(), Some(90.0));
        assert_eq!(processes[79]["pid"], 1010);
        assert_eq!(processes[79]["rss_mb"].as_f64(), Some(11.0));
        let first = &processes[0];
        for key in ["pid", "name", "user", "uid", "rss_kb", "rss_mb", "critical", "cmd"] {
            assert!(first.get(key).is_some(), "campo ausente: {key}");
        }
        assert_eq!(first["cmd"], "/usr/bin/proc-89 --flag");
        assert_eq!(first["critical"], false);

        // Ordenação com empate: menor PID primeiro.
        let mut tied = vec![
            MemoryRow {
                pid: 20,
                name: "b".into(),
                user: "u".into(),
                uid: 1,
                rss_kb: 2048,
                cmd: "b".into(),
                critical: false,
            },
            MemoryRow {
                pid: 10,
                name: "a".into(),
                user: "u".into(),
                uid: 1,
                rss_kb: 2048,
                cmd: "a".into(),
                critical: false,
            },
        ];
        sort_memory_rows(&mut tied);
        assert_eq!(tied.iter().map(|r| r.pid).collect::<Vec<_>>(), vec![10, 20]);
    }

    #[test]
    fn coleta_memoria_filtra_uid_pid_atual_e_threads_de_kernel() {
        let root = TempRoot::new("memoria");
        let p = root.path();
        write_fake_proc(p, 100, "asustufd", 1000, Some(4096 * 1024), b"/usr/bin/asustufd\0");
        write_fake_proc(p, 101, "firefox", 1000, Some(2048), b"/usr/bin/firefox\0--new\0");
        write_fake_proc(p, 102, "rootproc", 1001, Some(8192), b"/usr/bin/rootproc\0");
        write_fake_proc(p, 103, "kthread", 1000, Some(0), b"");
        write_fake_proc(p, 104, "bash", 1000, Some(1024), b"/bin/bash\0");
        write_fake_proc(p, 105, "semrss", 1000, None, b"/usr/bin/semrss\0");
        write_fake_proc(p, 106, "so-nulos", 1000, Some(300), b"\0\0");
        fs::create_dir_all(p.join("107")).expect("diretório sem status");
        fs::create_dir_all(p.join("sys")).expect("diretório não numérico");
        write_fake_proc(p, 0, "zero", 1000, Some(500), b"/zero\0");

        let users = users_fake();
        let mut rows = collect_memory_rows(p, 1000, 100, &users);
        sort_memory_rows(&mut rows);
        let pids: Vec<i64> = rows.iter().map(|r| r.pid).collect();
        assert_eq!(pids, vec![101, 104]);

        let firefox = &rows[0];
        assert_eq!(firefox.name, "firefox");
        assert_eq!(firefox.user, "turie");
        assert_eq!(firefox.uid, 1000);
        assert_eq!(firefox.rss_kb, 2048);
        assert_eq!(firefox.cmd, "/usr/bin/firefox --new");
        assert!(!firefox.critical);

        let bash = &rows[1];
        assert_eq!(bash.name, "bash");
        assert!(bash.critical, "shell deve ser marcado como crítico");
    }

    fn gpu_row(pid: i64, name: &str, rss_kb: u64, gpu_memory_mb: Option<u64>) -> GpuRow {
        GpuRow {
            pid,
            name: name.into(),
            user: "turie".into(),
            uid: Some(1000),
            rss_kb,
            gpu_memory_mb,
            cmd: format!("/usr/bin/{name}"),
            critical: is_critical(name),
        }
    }

    #[test]
    fn gpu_json_ordena_por_memoria_e_usa_null_para_fd_only() {
        let mut rows = vec![
            gpu_row(4, "fd_pequeno", 1024, None),
            gpu_row(2, "gpu_pequeno", 1000, Some(94)),
            gpu_row(3, "gpu_grande", 500, Some(2048)),
            gpu_row(1, "fd_grande", 4096, None),
            gpu_row(5, "gpu_empate_mais_rss", 2000, Some(94)),
            gpu_row(6, "kwin_wayland", 12345, None),
        ];
        sort_gpu_rows(&mut rows);
        let pids: Vec<i64> = rows.iter().map(|r| r.pid).collect();
        // Conhecidos primeiro (maior GPU memória, depois maior RSS); os sem
        // memória de GPU (null) vêm depois, por RSS decrescente.
        assert_eq!(pids, vec![3, 5, 2, 6, 1, 4]);

        let json_rows: Vec<Value> = rows.iter().map(GpuRow::to_json).collect();
        assert_eq!(json_rows[0]["gpu_memory_mb"], 2048);
        assert_eq!(json_rows[1]["gpu_memory_mb"], 94);
        assert_eq!(json_rows[2]["gpu_memory_mb"], 94);
        assert!(json_rows[3]["gpu_memory_mb"].is_null());
        assert_eq!(json_rows[3]["rss_mb"].as_f64(), Some(12.1));
        assert_eq!(json_rows[3]["critical"], true);
        assert_eq!(json_rows[4]["rss_mb"].as_f64(), Some(4.0));
        assert!(json_rows[4].get("rss_kb").is_none()); // não exposto no JSON
        for key in [
            "pid",
            "name",
            "user",
            "uid",
            "rss_mb",
            "gpu_memory_mb",
            "cmd",
            "critical",
        ] {
            assert!(json_rows[0].get(key).is_some(), "campo ausente: {key}");
        }
    }

    #[test]
    fn coleta_gpu_une_nvidia_e_fd_em_proc_falso() {
        let root = TempRoot::new("gpu");
        let p = root.path();
        let users = users_fake();
        let self_pid = 100;

        // Processo atual: excluído mesmo tendo fd de GPU e entrada no nvidia-smi.
        write_fake_proc(p, self_pid, "asustufd", 1000, Some(50 * 1024), b"/usr/bin/asustufd\0");
        add_fd_link(p, self_pid, 3, "/dev/nvidiactl");

        // Firefox: aparece no nvidia-smi (duas linhas) e também tem fd.
        write_fake_proc(
            p,
            201,
            "firefox",
            1000,
            Some(512 * 1024),
            b"/usr/lib/firefox/firefox\0--gpu\0",
        );
        add_fd_link(p, 201, 3, "/dev/nvidiactl");
        add_fd_link(p, 201, 4, "/dev/dri/renderD129");

        // Outro usuário, descoberto só por fd: deve aparecer com uid/user.
        write_fake_proc(p, 202, "game", 1001, Some(1024 * 1024), b"/opt/game\0--fullscreen\0");
        add_fd_link(p, 202, 5, "/dev/nvidia0");

        // Processo crítico descoberto por fd.
        write_fake_proc(p, 203, "kwin_wayland", 1000, Some(1000), b"/usr/bin/kwin_wayland\0");
        add_fd_link(p, 203, 3, "/dev/nvidia-modeset");

        // Sem fd /dev/nvidia e fora do nvidia-smi: não deve entrar.
        write_fake_proc(p, 204, "editor", 1000, Some(2048 * 1024), b"/usr/bin/editor\0");

        // Comando nvidia-smi: não deve entrar nem pelo nvidia-smi nem pelo fd.
        write_fake_proc(
            p,
            205,
            "nvidia-smi",
            1000,
            Some(10 * 1024),
            b"nvidia-smi\0--query-compute-apps\0",
        );
        add_fd_link(p, 205, 3, "/dev/nvidiactl");

        let nv_entries = vec![
            NvidiaProc {
                pid: self_pid,
                process_name: "/usr/bin/asustufd".into(),
                gpu_memory_mb: Some(1),
            },
            NvidiaProc {
                pid: 201,
                process_name: "/usr/lib/firefox/firefox".into(),
                gpu_memory_mb: Some(94),
            },
            NvidiaProc {
                pid: 201,
                process_name: "/usr/lib/firefox/firefox".into(),
                gpu_memory_mb: Some(6),
            },
            NvidiaProc {
                pid: 203,
                process_name: "/usr/bin/kwin_wayland".into(),
                gpu_memory_mb: None,
            },
            NvidiaProc {
                pid: 205,
                process_name: "/usr/bin/nvidia-smi".into(),
                gpu_memory_mb: Some(2),
            },
            // SEM /proc legível: mantido com fallbacks do nvidia-smi.
            NvidiaProc {
                pid: 999,
                process_name: "/opt/ghost/app".into(),
                gpu_memory_mb: None,
            },
        ];

        let mut rows = collect_gpu_rows(p, self_pid, &nv_entries, &users);
        sort_gpu_rows(&mut rows);
        let pids: Vec<i64> = rows.iter().map(|r| r.pid).collect();
        assert_eq!(pids, vec![201, 202, 203, 999]);

        let firefox = &rows[0];
        assert_eq!(firefox.name, "firefox");
        assert_eq!(firefox.user, "turie");
        assert_eq!(firefox.uid, Some(1000));
        assert_eq!(firefox.rss_kb, 512 * 1024);
        assert_eq!(firefox.gpu_memory_mb, Some(100));
        assert_eq!(firefox.cmd, "/usr/lib/firefox/firefox --gpu");
        assert!(!firefox.critical);

        let game = &rows[1];
        assert_eq!(game.name, "game");
        assert_eq!(game.user, "outro");
        assert_eq!(game.uid, Some(1001));
        assert_eq!(game.rss_kb, 1024 * 1024);
        assert_eq!(game.gpu_memory_mb, None);

        let kwin = &rows[2];
        assert_eq!(kwin.name, "kwin_wayland");
        assert_eq!(kwin.gpu_memory_mb, None);
        assert!(kwin.critical);

        let ghost = &rows[3];
        assert_eq!(ghost.name, "app");
        assert_eq!(ghost.user, "desconhecido");
        assert_eq!(ghost.uid, None);
        assert_eq!(ghost.rss_kb, 0);
        assert_eq!(ghost.gpu_memory_mb, None);
        assert_eq!(ghost.cmd, "");
        assert!(!ghost.critical);
        let ghost_json = ghost.to_json();
        assert!(ghost_json["gpu_memory_mb"].is_null());
        assert!(ghost_json["uid"].is_null());
        assert_eq!(ghost_json["rss_mb"].as_f64(), Some(0.0));
    }

    #[test]
    fn kill_processes_recusa_lista_vazia_invalidos_e_o_proprio_pid() {
        let empty = kill_processes(&[]);
        assert_eq!(empty["ok"], false);
        assert_eq!(empty["killed"], 0);
        assert!(empty["error"]
            .as_str()
            .map(|s| !s.is_empty())
            .unwrap_or(false));

        let self_pid = std::process::id() as i64;
        // Nenhum destes pode receber sinal: <= 0 é inválido e o PID atual é
        // bloqueado antes de qualquer chamada ao utilitário kill.
        let out = kill_processes(&[0, -7, self_pid, self_pid]);
        assert_eq!(out["ok"], false);
        assert_eq!(out["killed"], 0);
        assert!(out["error"]
            .as_str()
            .map(|s| !s.is_empty())
            .unwrap_or(false));

        let results = out["results"].as_array().expect("array de resultados");
        assert_eq!(results.len(), 3, "PID duplicado deve ser avaliado uma vez");
        assert!(results.iter().all(|r| r["ok"] == false));
        assert!(results
            .iter()
            .all(|r| r.get("name").is_some() && r.get("reason").is_some()));

        let skipped: Vec<i64> = out["skipped"]
            .as_array()
            .expect("array de ignorados")
            .iter()
            .filter_map(|v| v.as_i64())
            .collect();
        assert_eq!(skipped, vec![0, -7, self_pid]);

        let own = results
            .iter()
            .find(|r| r["pid"].as_i64() == Some(self_pid))
            .expect("resultado do PID atual");
        assert!(own["reason"]
            .as_str()
            .unwrap_or("")
            .contains("próprio processo"));
    }
}
