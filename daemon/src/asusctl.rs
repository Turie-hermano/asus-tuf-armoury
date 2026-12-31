//! Integração com `asusctl`/`asusd` para bateria e `panel_overdrive`.
//!
//! Esta camada mantém o contrato JSON da UI e concentra as chamadas ao CLI do
//! `asusctl` (leitura e escrita via `asusd`, sem escrever diretamente em sysfs
//! para não duplicar o gerenciamento do daemon ASUS). Quando o `asusctl`/`asusd`
//! não está disponível, a leitura de status usa sysfs como fallback; escritas
//! continuam exigindo `asusctl` (e root/polkit pelo helper).
//!
//! O MUX ao vivo (`asustufmux.ko`/`mux_switch`), Otimizado/auto-MUX, GameVisual,
//! cardwire/Eco, política, áudio e detecção de jogos permanecem extensões
//! próprias e não passam por este módulo.

use crate::{cmd_output, read_trim};
use serde_json::{json, Value};
use std::fs;
use std::path::Path;

pub const BATTERY_MIN: i64 = 20;
pub const BATTERY_MAX: i64 = 100;

pub const PANEL_OVERDRIVE_PROPERTY: &str = "panel_overdrive";
pub const PANEL_OVERDRIVE_SYSFS: &str =
    "/sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value";

/// Valida o percentual de bateria aceito pelo `asusctl` (20..=100).
pub fn validate_battery_percent(percent: i64) -> Result<i64, String> {
    if (BATTERY_MIN..=BATTERY_MAX).contains(&percent) {
        Ok(percent)
    } else {
        Err(format!(
            "percentual de bateria inválido: {percent} (use {BATTERY_MIN}..={BATTERY_MAX})"
        ))
    }
}

/// Verifica se o asusd está ativo no sistema. O fallback de leitura em sysfs
/// só é permitido quando o asusd está ausente/inativo; com o asusd ativo, a
/// fonte de verdade é o asusctl/D-Bus (evita leitura divergente/dupla escrita).
fn asusd_active() -> bool {
    let (rc, out, _err) = cmd_output("systemctl", &["is-active", "asusd"]);
    rc == 0 && out.trim() == "active"
}

fn missing_attribute_output(text: &str) -> bool {
    let t = text.to_ascii_lowercase();
    t.contains("not found") || t.contains("unknown") || t.contains("invalid") || t.contains("não encontrado")
}

/// Extrai o número da primeira sequência de dígitos de um texto.
fn first_integer(text: &str) -> Option<i64> {
    let bytes = text.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i].is_ascii_digit() {
            let start = i;
            while i < bytes.len() && bytes[i].is_ascii_digit() {
                i += 1;
            }
            if let Ok(v) = text[start..i].parse::<i64>() {
                return Some(v);
            }
        } else {
            i += 1;
        }
    }
    None
}

/// Parser de `asusctl battery info`:
/// `Current battery charge limit: 85%` -> `Some(85)`.
pub fn parse_battery_info_output(text: &str) -> Option<i64> {
    for line in text.lines() {
        if line.to_ascii_lowercase().contains("limit") {
            if let Some(v) = first_integer(line) {
                if (0..=100).contains(&v) {
                    return Some(v);
                }
            }
        }
    }
    None
}

/// Parser do valor sysfs `charge_control_end_threshold`.
pub fn parse_battery_sysfs_value(raw: &str) -> Option<i64> {
    let v: i64 = raw.trim().parse().ok()?;
    if (0..=100).contains(&v) {
        Some(v)
    } else {
        None
    }
}

/// Monta os argumentos de `asusctl battery oneshot [percent]`, validando o
/// percentual opcional antes de executar qualquer comando.
pub fn build_battery_oneshot_args(percent: Option<i64>) -> Result<Vec<String>, String> {
    let mut args = vec!["battery".to_string(), "oneshot".to_string()];
    match percent {
        None => {}
        // No asusctl 6.5.0, `battery oneshot 100` grava 100 como novo limite-base.
        // Para carga única até 100% preservando o limite configurado, o correto
        // é chamar `asusctl battery oneshot` sem argumento.
        Some(100) => {}
        Some(p) => {
            validate_battery_percent(p)?;
            return Err(format!(
                "carga única aceita apenas 100% ou sem percentual (informado {p}); \
                 no asusctl o argumento percentual altera o limite-base — use `battery limit` antes se necessário"
            ));
        }
    }
    Ok(args)
}

/// Converte um token textual de booleano vindo do asusctl/sysfs.
pub fn parse_bool_token(token: &str) -> Option<bool> {
    match token.trim().to_ascii_lowercase().as_str() {
        "1" | "true" | "on" | "yes" | "enabled" => Some(true),
        "0" | "false" | "off" | "no" | "disabled" => Some(false),
        _ => None,
    }
}

/// Converte o argumento de `panel-overdrive set` (`0|1|true|false`).
pub fn parse_bool_flag(arg: &str) -> Option<bool> {
    match arg.trim().to_ascii_lowercase().as_str() {
        "1" | "true" => Some(true),
        "0" | "false" => Some(false),
        _ => None,
    }
}

/// Interpreta a expressão de `current:` do `asusctl armoury get`.
///
/// O asusctl marca o valor selecionado entre parênteses, por exemplo
/// `[0,(1)]` (1 selecionado) ou `[(0),1]` (0 selecionado). Formatos simples
/// (`current: 1`) também são aceitos.
fn parse_current_expr(expr: &str) -> Option<bool> {
    let expr = expr.trim();
    if expr.is_empty() {
        return None;
    }
    if let Some(open) = expr.find('(') {
        let rest = &expr[open + 1..];
        let close = rest.find(')')?;
        return parse_bool_token(&rest[..close]);
    }
    // Sem parênteses, só aceita um valor escalar simples (`current: 1`).
    // Listas como `[0,1]` são ambíguas e não devem escolher um valor arbitrário.
    if expr.contains('[') || expr.contains(']') {
        return None;
    }
    let token = expr.trim();
    if !token.is_empty() && token.chars().all(|c| c.is_ascii_alphanumeric()) {
        parse_bool_token(token)
    } else {
        None
    }
}

/// Parser de `asusctl armoury get <property>` para atributos booleanos.
///
/// Fixture esperada (pode conter outros atributos antes/depois):
/// ```text
/// panel_overdrive:
///   current: [0,(1)]
/// ```
pub fn parse_armoury_bool_output(property: &str, output: &str) -> Option<bool> {
    let lines: Vec<&str> = output.lines().collect();
    let mut i = 0;
    while i < lines.len() {
        let trimmed = lines[i].trim();
        if let Some(rest) = trimmed
            .strip_prefix(property)
            .and_then(|r| r.strip_prefix(':'))
        {
            let rest = rest.trim();
            if !rest.is_empty() {
                return parse_current_expr(rest);
            }
            let mut j = i + 1;
            while j < lines.len() {
                let lt = lines[j].trim();
                if lt.is_empty() {
                    j += 1;
                    continue;
                }
                if let Some(expr) = lt.strip_prefix("current:") {
                    return parse_current_expr(expr);
                }
                // Próximo atributo antes de achar `current:`: bloco sem valor.
                break;
            }
        }
        i += 1;
    }
    None
}

/// Parser de `asusctl armoury get panel_overdrive`.
pub fn parse_panel_overdrive_output(output: &str) -> Option<bool> {
    parse_armoury_bool_output(PANEL_OVERDRIVE_PROPERTY, output)
}

/// Parser do valor sysfs de `panel_overdrive/current_value`.
pub fn parse_panel_overdrive_sysfs(raw: &str) -> Option<bool> {
    parse_bool_token(raw)
}

fn read_sysfs_battery_limit() -> Option<i64> {
    let base = Path::new("/sys/class/power_supply");
    let mut names: Vec<String> = fs::read_dir(base)
        .ok()?
        .flatten()
        .map(|e| e.file_name().to_string_lossy().to_string())
        .collect();
    names.sort();
    let attr = "charge_control_end_threshold";
    // Prefere BAT* (contrato /sys/class/power_supply/BAT*/...).
    for name in names.iter().filter(|n| n.starts_with("BAT")) {
        if let Some(raw) = read_trim(base.join(name).join(attr)) {
            if let Some(v) = parse_battery_sysfs_value(&raw) {
                return Some(v);
            }
        }
    }
    // Fallback: qualquer power_supply do tipo Battery que exponha o atributo.
    for name in &names {
        if name.starts_with("BAT") {
            continue;
        }
        let dir = base.join(name);
        if read_trim(dir.join("type")).as_deref() != Some("Battery") {
            continue;
        }
        if let Some(raw) = read_trim(dir.join(attr)) {
            if let Some(v) = parse_battery_sysfs_value(&raw) {
                return Some(v);
            }
        }
    }
    None
}

fn read_sysfs_panel_overdrive() -> Option<bool> {
    let raw = read_trim(PANEL_OVERDRIVE_SYSFS)?;
    parse_panel_overdrive_sysfs(&raw)
}

/// Executa o asusctl e devolve (stdout, stderr) ou uma mensagem de erro.
fn run_asusctl(args: &[String]) -> Result<(String, String), String> {
    let refs: Vec<&str> = args.iter().map(String::as_str).collect();
    let (rc, out, err) = cmd_output("asusctl", &refs);
    let ok = rc == 0 && !out.contains("Error:") && !err.contains("Error:");
    if ok {
        Ok((out, err))
    } else {
        let detail = if !err.trim().is_empty() {
            err.trim().to_string()
        } else if !out.trim().is_empty() {
            out.trim().to_string()
        } else {
            format!("rc={rc}")
        };
        Err(format!("asusctl {} falhou (rc={rc}): {}", refs.join(" "), detail))
    }
}

/// Lê o limite de carga da bateria via sysfs e/ou `asusctl battery info`.
///
/// Contrato de sucesso: `{ok:true,supported:true,limit:N,min:20,max:100}`.
/// Sem bateria/atributo: `{ok:true,supported:false,limit:null,min:20,max:100}`.
pub fn battery_info() -> Value {
    let asusd = asusd_active();
    let (rc, out, err) = cmd_output("asusctl", &["battery", "info"]);
    if rc == 0 {
        if let Some(limit) = parse_battery_info_output(&out) {
            return json!({
                "ok": true,
                "supported": true,
                "limit": limit,
                "min": BATTERY_MIN,
                "max": BATTERY_MAX,
            });
        }
        if !asusd {
            if let Some(limit) = read_sysfs_battery_limit() {
                return json!({
                    "ok": true,
                    "supported": true,
                    "limit": limit,
                    "min": BATTERY_MIN,
                    "max": BATTERY_MAX,
                });
            }
        }
        return json!({
            "ok": true,
            "supported": false,
            "limit": Value::Null,
            "min": BATTERY_MIN,
            "max": BATTERY_MAX,
        });
    }
    // Com asusd inativo/ausente, sysfs é o fallback de leitura permitido.
    if !asusd {
        if let Some(limit) = read_sysfs_battery_limit() {
            return json!({
                "ok": true,
                "supported": true,
                "limit": limit,
                "min": BATTERY_MIN,
                "max": BATTERY_MAX,
            });
        }
        return json!({
            "ok": true,
            "supported": false,
            "limit": Value::Null,
            "min": BATTERY_MIN,
            "max": BATTERY_MAX,
        });
    }
    // asusd ativo mas a chamada falhou: não usar sysfs como fallback silencioso.
    let detail = if !err.trim().is_empty() { err.trim() } else { out.trim() };
    json!({
        "ok": false,
        "error": format!("asusctl battery info falhou com asusd ativo (rc={rc}): {detail}"),
    })
}

/// Aplica o limite de carga via `asusctl battery limit <n>` e relê o estado.
pub fn battery_limit(percent: i64) -> Value {
    let percent = match validate_battery_percent(percent) {
        Ok(p) => p,
        Err(e) => return json!({"ok": false, "error": e}),
    };
    let args = vec![
        "battery".to_string(),
        "limit".to_string(),
        percent.to_string(),
    ];
    if let Err(e) = run_asusctl(&args) {
        return json!({"ok": false, "error": e});
    }
    let info = battery_info();
    if info["supported"].as_bool() == Some(true) {
        info
    } else {
        // A escrita retornou sucesso; mantém o contrato mesmo se a releitura
        // imediata não estiver disponível.
        json!({
            "ok": true,
            "supported": true,
            "limit": percent,
            "min": BATTERY_MIN,
            "max": BATTERY_MAX,
        })
    }
}

/// Executa `asusctl battery oneshot [percent]` (recarga única).
pub fn battery_oneshot(percent: Option<i64>) -> Value {
    let args = match build_battery_oneshot_args(percent) {
        Ok(a) => a,
        Err(e) => return json!({"ok": false, "error": e}),
    };
    match run_asusctl(&args) {
        Ok((_out, _err)) => json!({
            "ok": true,
            "oneshot": true,
            "percent": percent,
        }),
        Err(e) => json!({"ok": false, "error": e}),
    }
}

/// Lê o estado do `panel_overdrive` via `asusctl armoury get` com fallback de
/// leitura em sysfs.
///
/// Contrato: `{ok:true,supported:true,enabled:true|false}` ou, sem o atributo,
/// `{ok:true,supported:false,enabled:null}`.
pub fn panel_overdrive_status() -> Value {
    let asusd = asusd_active();
    let (rc, out, err) = cmd_output(
        "asusctl",
        &["armoury", "get", PANEL_OVERDRIVE_PROPERTY],
    );
    if rc == 0 {
        if let Some(enabled) = parse_panel_overdrive_output(&out) {
            return json!({
                "ok": true,
                "supported": true,
                "enabled": enabled,
            });
        }
        if !asusd {
            if let Some(enabled) = read_sysfs_panel_overdrive() {
                return json!({
                    "ok": true,
                    "supported": true,
                    "enabled": enabled,
                });
            }
        }
        if missing_attribute_output(&out) || !asusd {
            return json!({
                "ok": true,
                "supported": false,
                "enabled": Value::Null,
            });
        }
        return json!({
            "ok": false,
            "error": "asusctl armoury get panel_overdrive não retornou um valor reconhecível com asusd ativo",
        });
    }
    if !asusd {
        if let Some(enabled) = read_sysfs_panel_overdrive() {
            return json!({
                "ok": true,
                "supported": true,
                "enabled": enabled,
            });
        }
        return json!({
            "ok": true,
            "supported": false,
            "enabled": Value::Null,
        });
    }
    if missing_attribute_output(&format!("{out}\n{err}")) {
        return json!({
            "ok": true,
            "supported": false,
            "enabled": Value::Null,
        });
    }
    let detail = if !err.trim().is_empty() { err.trim() } else { out.trim() };
    json!({
        "ok": false,
        "error": format!("asusctl armoury get panel_overdrive falhou com asusd ativo (rc={rc}): {detail}"),
    })
}

/// Aplica `panel_overdrive` via `asusctl armoury set panel_overdrive <0|1>` e
/// relê o estado. Não escreve diretamente em sysfs para não disputar com o
/// `asusd`.
pub fn panel_overdrive_set(enabled: bool) -> Value {
    let args = vec![
        "armoury".to_string(),
        "set".to_string(),
        PANEL_OVERDRIVE_PROPERTY.to_string(),
        if enabled {
            "1".to_string()
        } else {
            "0".to_string()
        },
    ];
    if let Err(e) = run_asusctl(&args) {
        return json!({"ok": false, "error": e});
    }
    let st = panel_overdrive_status();
    if st["ok"].as_bool() == Some(true) && st["supported"].as_bool() == Some(true) {
        st
    } else {
        json!({
            "ok": true,
            "supported": true,
            "enabled": enabled,
            "warning": "panel_overdrive aplicado, mas a releitura de status não confirmou o valor",
        })
    }
}

/// Parser de `asusctl info` (somente leitura). Complementa a identidade DMI
/// com família/placa informadas pelo asusd; não substitui o modelo DMI nos gates.
pub fn parse_asusctl_info_output(text: &str) -> Value {
    let mut software_version = String::new();
    let mut product_family = String::new();
    let mut board_name = String::new();
    for line in text.lines() {
        let t = line.trim();
        if let Some(v) = t.strip_prefix("Software version:") {
            software_version = v.trim().to_string();
        } else if let Some(v) = t.strip_prefix("Product family:") {
            product_family = v.trim().to_string();
        } else if let Some(v) = t.strip_prefix("Board name:") {
            board_name = v.trim().to_string();
        }
    }
    let ok = !software_version.is_empty() || !product_family.is_empty() || !board_name.is_empty();
    json!({
        "ok": ok,
        "software_version": if software_version.is_empty() { Value::Null } else { json!(software_version) },
        "product_family": if product_family.is_empty() { Value::Null } else { json!(product_family) },
        "board_name": if board_name.is_empty() { Value::Null } else { json!(board_name) },
    })
}

pub fn asusctl_info() -> Value {
    let (rc, out, err) = cmd_output("asusctl", &["info"]);
    if rc != 0 {
        return json!({
            "ok": false,
            "error": format!("asusctl info falhou (rc={rc}): {}", err.trim()),
        });
    }
    let mut v = parse_asusctl_info_output(&out);
    if v.get("ok").and_then(|x| x.as_bool()) == Some(true) {
        return v;
    }
    v["stdout"] = json!(out.trim());
    v
}

fn strip_quotes(s: &str) -> String {
    let t = s.trim();
    t.strip_prefix('"')
        .and_then(|x| x.strip_suffix('"'))
        .unwrap_or(t)
        .to_string()
}

fn parse_ron_list(val: &str) -> Vec<String> {
    let Some(start) = val.find('[') else { return Vec::new() };
    let end = val.rfind(']').unwrap_or(val.len());
    if start + 1 >= end {
        return Vec::new();
    }
    val[start + 1..end]
        .split(',')
        .map(|x| strip_quotes(x.trim()))
        .filter(|x| !x.is_empty())
        .collect()
}

/// Parser somente leitura do mapa `aura_support.ron` instalado pelo asusd.
/// Extrai as entradas que importam para capability (device/product/layout,
/// modos básicos e zonas de energia), sem executar nada e sem escrever.
pub fn parse_aura_support(text: &str) -> Vec<Value> {
    let mut entries: Vec<Value> = Vec::new();
    let mut current: Option<serde_json::Map<String, Value>> = None;
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line == "([" || line == "])" {
            continue;
        }
        if current.is_none() {
            if line == "(" || line.starts_with("( ") {
                current = Some(serde_json::Map::new());
            }
            continue;
        }
        if line.starts_with(')') {
            if let Some(map) = current.take() {
                if map.contains_key("device_name") {
                    entries.push(Value::Object(map));
                }
            }
            continue;
        }
        let Some((key, value)) = line.split_once(':') else { continue };
        let key = key.trim();
        let value = value.trim().trim_end_matches(',');
        let Some(obj) = current.as_mut() else { continue };
        match key {
            "device_name" | "product_id" | "layout_name" => {
                obj.insert(key.to_string(), json!(strip_quotes(value)));
            }
            "basic_modes" | "basic_zones" | "power_zones" => {
                obj.insert(key.to_string(), json!(parse_ron_list(value)));
            }
            _ => {}
        }
    }
    entries
}

fn model_tokens(model: &str) -> Vec<String> {
    model
        .split(|c: char| !c.is_ascii_alphanumeric())
        .filter(|s| !s.is_empty())
        .map(|s| s.to_ascii_uppercase())
        .collect()
}

/// Casa uma entrada do mapa Aura com a identidade do aparelho. Exige igualdade
/// exata de `device_name` com `board_name`/token do modelo DMI (ou `product_id`
/// quando ambos existem); não usa prefixo nem "parecido" para não prometer Aura.
pub fn match_aura_entry(
    entries: &[Value],
    model: &str,
    board_name: &str,
    product_id: &str,
) -> Option<Value> {
    let board = board_name.trim().to_ascii_uppercase();
    let pid = product_id.trim().to_ascii_lowercase();
    let tokens = model_tokens(model);
    let model_upper = model.trim().to_ascii_uppercase();
    for entry in entries {
        let device = entry.get("device_name").and_then(|v| v.as_str()).unwrap_or("").trim().to_ascii_uppercase();
        let entry_pid = entry.get("product_id").and_then(|v| v.as_str()).unwrap_or("").trim().to_ascii_lowercase();
        if !entry_pid.is_empty() && !pid.is_empty() && entry_pid == pid {
            return Some(entry.clone());
        }
        if device.is_empty() {
            continue;
        }
        if (!board.is_empty() && device == board)
            || device == model_upper
            || tokens.iter().any(|t| *t == device)
        {
            return Some(entry.clone());
        }
    }
    None
}

/// Estado somente leitura do mapa Aura da versão instalada do asusd.
pub fn aura_support_state(
    path: &Path,
    model: &str,
    board_name: &str,
    product_id: &str,
) -> Value {
    let path_str = path.to_string_lossy().to_string();
    let text = match fs::read_to_string(path) {
        Ok(t) => t,
        Err(e) => {
            return json!({
                "ok": false,
                "available": false,
                "path": path_str,
                "matched": Value::Null,
                "entries": 0,
                "error": format!("nao foi possivel ler mapa Aura instalado: {e}"),
            });
        }
    };
    let entries = parse_aura_support(&text);
    let matched = match_aura_entry(&entries, model, board_name, product_id);
    json!({
        "ok": true,
        "available": !entries.is_empty(),
        "path": path_str,
        "matched": matched.unwrap_or(Value::Null),
        "entries": entries.len(),
    })
}

/// Parser de `asusctl armoury list` (somente leitura). Guarda cada atributo
/// listado com seus campos `current`/`default`/etc. A presença de um nome
/// específico complementa a detecção, mas não é usada como prova universal.
pub fn parse_armoury_list_output(text: &str) -> Value {
    let mut map = serde_json::Map::new();
    let mut current: Option<String> = None;
    for raw in text.lines() {
        let trimmed = raw.trim();
        if trimmed.is_empty() || trimmed.starts_with('[') {
            continue;
        }
        if !raw.starts_with(' ') && !raw.starts_with('\t') && trimmed.ends_with(':') {
            let name = trimmed.trim_end_matches(':').trim().to_string();
            if !name.is_empty() {
                map.insert(name.clone(), json!({}));
                current = Some(name);
            }
            continue;
        }
        let Some(name) = current.as_ref() else { continue };
        let Some((key, value)) = trimmed.split_once(':') else { continue };
        let key = key.trim();
        let value = value.trim();
        if key.is_empty() || value.is_empty() {
            continue;
        }
        if let Some(obj) = map.get_mut(name).and_then(|v| v.as_object_mut()) {
            obj.insert(key.to_string(), json!(value));
        }
    }
    Value::Object(map)
}

pub fn armoury_list() -> Value {
    let (rc, out, err) = cmd_output("asusctl", &["armoury", "list"]);
    if rc != 0 {
        return json!({
            "ok": false,
            "attributes": {},
            "error": format!("asusctl armoury list falhou (rc={rc}): {}", err.trim()),
        });
    }
    let attrs = parse_armoury_list_output(&out);
    let count = attrs.as_object().map(|m| m.len()).unwrap_or(0);
    json!({
        "ok": true,
        "attributes": attrs,
        "count": count,
    })
}

/// Parser de `asusctl profile list` (somente leitura): nomes disponíveis.
pub fn parse_profile_list_output(text: &str) -> Vec<String> {
    let mut out = Vec::new();
    for line in text.lines() {
        let t = line.trim();
        if t.is_empty()
            || t.to_ascii_lowercase().starts_with("error")
            || t.to_ascii_lowercase().starts_with("warn")
            || t.to_ascii_lowercase().starts_with("usage")
        {
            continue;
        }
        if !out.iter().any(|x| x == t) {
            out.push(t.to_string());
        }
    }
    out
}

/// Parser de `asusctl fan-curve --get-enabled` (somente leitura).
/// Ex.: `CPU: enabled: true, 50c:1%,65c:7%,...`
pub fn parse_fan_curve_enabled_output(text: &str) -> Value {
    let mut map = serde_json::Map::new();
    for line in text.lines() {
        let t = line.trim();
        let Some((fan, rest)) = t.split_once(':') else { continue };
        let fan = fan.trim();
        if !fan.eq_ignore_ascii_case("cpu") && !fan.eq_ignore_ascii_case("gpu") {
            continue;
        }
        let mut enabled = false;
        let mut temps: Vec<i64> = Vec::new();
        let mut pcts: Vec<i64> = Vec::new();
        for seg in rest.split(',') {
            let s = seg.trim();
            if let Some(v) = s.strip_prefix("enabled:") {
                enabled = v.trim().eq_ignore_ascii_case("true");
                continue;
            }
            let Some(pct_pos) = s.find('%') else { continue };
            let before = &s[..pct_pos];
            let Some((temp_s, pct_s)) = before.split_once(':') else { continue };
            let temp_s = temp_s.trim().trim_end_matches(|c: char| c == 'c' || c == 'C');
            if let (Ok(temp), Ok(pct)) = (temp_s.parse::<i64>(), pct_s.trim().parse::<i64>()) {
                temps.push(temp);
                pcts.push(pct);
            }
        }
        map.insert(
            fan.to_ascii_lowercase(),
            json!({
                "fan": fan,
                "enabled": enabled,
                "temps": temps,
                "pcts": pcts,
            }),
        );
    }
    Value::Object(map)
}

/// Parser somente leitura de `/etc/asusd/fan_curves.ron`: curvas atuais por
/// perfil (`balanced`/`performance`/`quiet`/`custom`) e ventoinha (`cpu`/`gpu`).
/// O asusd continua dono das curvas; nada aqui escreve ou reseta para padrão.
pub fn parse_fan_curves_ron(text: &str) -> Value {
    let mut profiles = serde_json::Map::new();
    let mut current_profile: Option<String> = None;
    let mut current_curve: Option<serde_json::Map<String, Value>> = None;
    for raw in text.lines() {
        let t = raw.trim();
        if t.is_empty() || t.starts_with("//") {
            continue;
        }
        if current_curve.is_none() {
            if t == "]," || t == "]" {
                current_profile = None;
                continue;
            }
            if current_profile.is_some() && t == "(" {
                current_curve = Some(serde_json::Map::new());
                continue;
            }
            if current_profile.is_none() {
                if let Some((key, rest)) = t.split_once(':') {
                    let key = key.trim();
                    let rest = rest.trim();
                    if key == "profiles" || !rest.starts_with('[') {
                        continue;
                    }
                    let k = key.to_ascii_lowercase();
                    profiles.insert(k.clone(), json!({}));
                    if !rest.starts_with("[]") {
                        current_profile = Some(k);
                    }
                }
            }
            continue;
        }
        if t.starts_with(')') {
            if let Some(curve) = current_curve.take() {
                let fan = curve.get("fan").and_then(|v| v.as_str()).unwrap_or("").to_ascii_lowercase();
                if let (Some(prof), false) = (current_profile.as_ref(), fan.is_empty()) {
                    if let Some(obj) = profiles.get_mut(prof).and_then(|v| v.as_object_mut()) {
                        obj.insert(fan, Value::Object(curve));
                    }
                }
            }
            continue;
        }
        let Some((key, value)) = t.split_once(':') else { continue };
        let key = key.trim();
        let value = value.trim().trim_end_matches(',');
        let Some(curve) = current_curve.as_mut() else { continue };
        match key {
            "fan" => {
                curve.insert("fan".into(), json!(strip_quotes(value)));
            }
            "pwm" => {
                curve.insert("pwm".into(), json!(crate::parse_int_list(value)));
            }
            "temp" => {
                curve.insert("temp".into(), json!(crate::parse_int_list(value)));
            }
            "enabled" => {
                curve.insert("enabled".into(), json!(value == "true"));
            }
            _ => {}
        }
    }
    Value::Object(profiles)
}

/// Parser somente leitura dos tunings AC/DC de `/etc/asusd/asusd.ron`
/// (`ac_profile_tunings`/`dc_profile_tunings`), normalizando os campos usados
/// pela UI (`pl1`, `pl2`, `boost`, `temp`) e `enabled` por perfil.
pub fn parse_asusd_ron_tunings(text: &str) -> Value {
    let mut out = json!({"ac": {}, "dc": {}});
    let mut section: Option<&'static str> = None;
    let mut depth: i32 = 0;
    let mut profile: Option<String> = None;
    let mut group = false;
    for raw in text.lines() {
        let t = raw.trim();
        if t.is_empty() || t.starts_with("//") {
            continue;
        }
        if section.is_none() {
            if t.starts_with("ac_profile_tunings:") {
                section = Some("ac");
                depth = t.matches('{').count() as i32;
                profile = None;
                group = false;
                continue;
            }
            if t.starts_with("dc_profile_tunings:") {
                section = Some("dc");
                depth = t.matches('{').count() as i32;
                profile = None;
                group = false;
                continue;
            }
            continue;
        }
        let sec = section.unwrap();
        if profile.is_none() {
            if let Some((name, rest)) = t.split_once(':') {
                if rest.trim().starts_with('(') {
                    let key = name.trim().to_ascii_lowercase();
                    if let Some(obj) = out.get_mut(sec).and_then(|v| v.as_object_mut()) {
                        obj.insert(key.clone(), json!({"enabled": false, "values": {}}));
                    }
                    profile = Some(key);
                    group = false;
                }
            }
        } else if let Some(prof_key) = profile.clone() {
            if t == ")," && !group {
                profile = None;
            } else if t.starts_with("group:") {
                group = !t.contains("{}");
            } else if group && t.starts_with('}') {
                group = false;
            } else if let Some((k, v)) = t.split_once(':') {
                let k = k.trim();
                let v = v.trim().trim_end_matches(',');
                if !group && k == "enabled" {
                    if let Some(p) = out
                        .get_mut(sec)
                        .and_then(|s| s.get_mut(&prof_key))
                        .and_then(|p| p.as_object_mut())
                    {
                        p.insert("enabled".into(), json!(v == "true"));
                    }
                } else if group {
                    let field = match k {
                        "PptPl1Spl" => Some("pl1"),
                        "PptPl2Sppt" => Some("pl2"),
                        "NvDynamicBoost" => Some("boost"),
                        "NvTempTarget" => Some("temp"),
                        _ => None,
                    };
                    if let (Some(field), Ok(num)) = (field, v.parse::<i64>()) {
                        if let Some(vals) = out
                            .get_mut(sec)
                            .and_then(|s| s.get_mut(&prof_key))
                            .and_then(|p| p.get_mut("values"))
                            .and_then(|v| v.as_object_mut())
                        {
                            vals.insert(field.into(), json!(num));
                        }
                    }
                }
            }
        }
        depth += t.matches('{').count() as i32 - t.matches('}').count() as i32;
        if depth <= 0 {
            section = None;
            profile = None;
            group = false;
            depth = 0;
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn valida_percentual_de_bateria() {
        assert_eq!(validate_battery_percent(20), Ok(20));
        assert_eq!(validate_battery_percent(85), Ok(85));
        assert_eq!(validate_battery_percent(100), Ok(100));
        assert!(validate_battery_percent(19).is_err());
        assert!(validate_battery_percent(0).is_err());
        assert!(validate_battery_percent(101).is_err());
        assert!(validate_battery_percent(-5).is_err());
    }

    #[test]
    fn parser_battery_info_fixtures() {
        assert_eq!(
            parse_battery_info_output("Current battery charge limit: 85%\n"),
            Some(85)
        );
        assert_eq!(
            parse_battery_info_output("Current battery charge limit: 100%"),
            Some(100)
        );
        assert_eq!(
            parse_battery_info_output("Current battery charge limit: 20%\r\n"),
            Some(20)
        );
        assert_eq!(parse_battery_info_output(""), None);
        assert_eq!(parse_battery_info_output("limite indisponível"), None);
        assert_eq!(
            parse_battery_info_output("Current battery charge limit: 150%\n"),
            None
        );
    }

    #[test]
    fn parser_sysfs_bateria_fixtures() {
        assert_eq!(parse_battery_sysfs_value("85\n"), Some(85));
        assert_eq!(parse_battery_sysfs_value(" 100 "), Some(100));
        assert_eq!(parse_battery_sysfs_value("20"), Some(20));
        assert_eq!(parse_battery_sysfs_value("0"), Some(0));
        assert_eq!(parse_battery_sysfs_value(""), None);
        assert_eq!(parse_battery_sysfs_value("abc"), None);
        assert_eq!(parse_battery_sysfs_value("101"), None);
    }

    #[test]
    fn oneshot_monta_argumentos_e_valida() {
        assert_eq!(
            build_battery_oneshot_args(None).unwrap(),
            vec!["battery".to_string(), "oneshot".to_string()]
        );
        // 100 explicito continua sendo carga unica ate 100% sem mudar o limite-base.
        assert_eq!(
            build_battery_oneshot_args(Some(100)).unwrap(),
            vec!["battery".to_string(), "oneshot".to_string()]
        );
        // Percentual diferente de 100 alteraria o limite-base no asusctl 6.5.0.
        assert!(build_battery_oneshot_args(Some(80)).is_err());
        assert!(build_battery_oneshot_args(Some(19)).is_err());
        assert!(build_battery_oneshot_args(Some(101)).is_err());
    }

    #[test]
    fn validacao_retorna_erro_sem_executar_comando() {
        let low = battery_limit(19);
        assert_eq!(low["ok"], false);
        assert!(low["error"].as_str().unwrap_or("").contains("20"));

        let high = battery_limit(101);
        assert_eq!(high["ok"], false);
        assert!(high["error"].as_str().unwrap_or("").contains("100"));

        let one = battery_oneshot(Some(10));
        assert_eq!(one["ok"], false);
        assert!(one["error"].as_str().is_some());
    }

    #[test]
    fn parser_panel_overdrive_saida_asusctl() {
        let fixture = "panel_overdrive:\n  current: [0,(1)]\n\nnv_dynamic_boost:\n  current: 5..[25]..25\n  default: 25\n";
        assert_eq!(parse_panel_overdrive_output(fixture), Some(true));
        assert_eq!(
            parse_panel_overdrive_output("panel_overdrive:\n  current: [(0),1]\n"),
            Some(false)
        );
        assert_eq!(
            parse_panel_overdrive_output("panel_overdrive:\n  current: [0,(0)]\n"),
            Some(false)
        );
        assert_eq!(
            parse_panel_overdrive_output("panel_overdrive:\n  current: 1\n"),
            Some(true)
        );
        assert_eq!(
            parse_panel_overdrive_output("panel_overdrive:\n  current: 0\n"),
            Some(false)
        );
        assert_eq!(
            parse_panel_overdrive_output("panel_overdrive: [0,(1)]\n"),
            Some(true)
        );
        // Outro atributo não pode ser confundido com panel_overdrive.
        assert_eq!(
            parse_panel_overdrive_output("nv_dynamic_boost:\n  current: [0,(1)]\n"),
            None
        );
        assert_eq!(
            parse_panel_overdrive_output("panel_overdrive:\n  current: [0,1]\n"),
            None
        );
        assert_eq!(parse_panel_overdrive_output(""), None);
    }

    #[test]
    fn parser_panel_overdrive_sysfs() {
        assert_eq!(parse_panel_overdrive_sysfs("1\n"), Some(true));
        assert_eq!(parse_panel_overdrive_sysfs("0\n"), Some(false));
        assert_eq!(parse_panel_overdrive_sysfs("true"), Some(true));
        assert_eq!(parse_panel_overdrive_sysfs("false"), Some(false));
        assert_eq!(parse_panel_overdrive_sysfs(""), None);
        assert_eq!(parse_panel_overdrive_sysfs("2"), None);
    }

    #[test]
    fn parser_argumento_booleano() {
        assert_eq!(parse_bool_flag("1"), Some(true));
        assert_eq!(parse_bool_flag("true"), Some(true));
        assert_eq!(parse_bool_flag("TRUE"), Some(true));
        assert_eq!(parse_bool_flag("0"), Some(false));
        assert_eq!(parse_bool_flag("false"), Some(false));
        assert_eq!(parse_bool_flag("on"), None);
        assert_eq!(parse_bool_flag(""), None);
    }

    #[test]
    fn parser_asusctl_info_complementa_identidade() {
        let fixture = "asusctl v6.5.0\n\nSoftware version: 6.5.0\n  Product family: ASUS TUF Gaming F15\n      Board name: FX507VV\n";
        let v = parse_asusctl_info_output(fixture);
        assert_eq!(v["ok"], true);
        assert_eq!(v["software_version"], "6.5.0");
        assert_eq!(v["product_family"], "ASUS TUF Gaming F15");
        assert_eq!(v["board_name"], "FX507VV");
        let empty = parse_asusctl_info_output("lixo");
        assert_eq!(empty["ok"], false);
    }

    #[test]
    fn parser_aura_support_e_match_exato() {
        let fixture = r#"([
    (
        device_name: "FA506I",
        product_id: "",
        layout_name: "fa506i",
        basic_modes: [Static, Breathe, RainbowCycle],
        basic_zones: [],
        advanced_type: r#None,
        power_zones: [Keyboard],
    ),
    (
        device_name: "FX507VV",
        product_id: "",
        layout_name: "fa506i",
        basic_modes: [Static, Breathe, RainbowCycle, RainbowWave, Pulse],
        basic_zones: [],
        advanced_type: r#None,
        power_zones: [Keyboard],
    ),
])"#;
        let entries = parse_aura_support(fixture);
        assert_eq!(entries.len(), 2);
        assert_eq!(entries[1]["device_name"], "FX507VV");
        assert_eq!(entries[1]["layout_name"], "fa506i");
        assert_eq!(entries[1]["basic_modes"].as_array().unwrap().len(), 5);
        assert_eq!(entries[1]["power_zones"][0], "Keyboard");

        let m = match_aura_entry(
            &entries,
            "ASUS TUF Gaming F15 FX507VV_FX507VV",
            "FX507VV",
            "",
        );
        assert_eq!(m.as_ref().unwrap()["layout_name"], "fa506i");
        // Modelo fora do mapa da versão instalada não casa por prefixo/parecido.
        assert!(match_aura_entry(&entries, "ASUS TUF Gaming A16 FA607NUQ_FA607NUQ", "FA607NUQ", "").is_none());
        assert!(match_aura_entry(&entries, "FX507", "FX507", "").is_none());
        // product_id idêntico também identifica a entrada.
        assert!(match_aura_entry(
            &[json!({"device_name": "X", "product_id": "1ce6"})],
            "Outro",
            "",
            "1CE6"
        ).is_some());
    }

    #[test]
    fn parser_profile_list_e_fan_curve_enabled() {
        let profiles = parse_profile_list_output("LowPower\nBalanced\nPerformance\n");
        assert_eq!(profiles, vec!["LowPower", "Balanced", "Performance"]);
        assert!(parse_profile_list_output("Error: asusd ausente").is_empty());

        let fixture = "CPU: enabled: true, 50c:1%,65c:7%,69c:12%,73c:18%,77c:30%,81c:41%,96c:50%,97c:100%\nGPU: enabled: false, 50c:1%,65c:5%,69c:10%,73c:14%,77c:25%,81c:32%,96c:43%,97c:100%\n";
        let v = parse_fan_curve_enabled_output(fixture);
        assert_eq!(v["cpu"]["enabled"], true);
        assert_eq!(v["cpu"]["temps"].as_array().unwrap().len(), 8);
        assert_eq!(v["cpu"]["pcts"][7], 100);
        assert_eq!(v["gpu"]["enabled"], false);
        assert_eq!(v["gpu"]["pcts"][0], 1);
    }

    #[test]
    fn parser_fan_curves_ron_leitura_por_perfil() {
        let fixture = r#"(
    profiles: (
        balanced: [
            (
                fan: CPU,
                pwm: (3, 18, 31, 48, 77, 105, 130, 255),
                temp: (50, 65, 69, 73, 77, 81, 96, 97),
                enabled: true,
            ),
            (
                fan: GPU,
                pwm: (3, 13, 26, 36, 64, 82, 112, 255),
                temp: (50, 65, 69, 73, 77, 81, 96, 97),
                enabled: false,
            ),
        ],
        quiet: [
            (
                fan: CPU,
                pwm: (2, 17, 48, 76, 104, 104, 104, 255),
                temp: (60, 64, 68, 72, 76, 76, 76, 97),
                enabled: true,
            ),
        ],
        custom: [],
    ),
)"#;
        let v = parse_fan_curves_ron(fixture);
        assert_eq!(v["balanced"]["cpu"]["enabled"], true);
        assert_eq!(v["balanced"]["cpu"]["pwm"][0], 3);
        assert_eq!(v["balanced"]["gpu"]["enabled"], false);
        assert_eq!(v["balanced"]["gpu"]["temp"][7], 97);
        assert_eq!(v["quiet"]["cpu"]["pwm"][7], 255);
        assert!(v.get("custom").is_some());
    }

    #[test]
    fn parser_asusd_ron_tunings_ac_dc() {
        let fixture = r#"(
    ac_profile_tunings: {
        Balanced: (
            enabled: false,
            group: {
                PptPl1Spl: 35,
                NvDynamicBoost: 25,
                PptPl2Sppt: 65,
                NvTempTarget: 80,
            },
        ),
        Quiet: (
            enabled: true,
            group: {
                NvTempTarget: 80,
                PptPl2Sppt: 70,
                NvDynamicBoost: 25,
                PptPl1Spl: 40,
            },
        ),
    },
    dc_profile_tunings: {
        Balanced: (
            enabled: false,
            group: {},
        ),
        Quiet: (
            enabled: true,
            group: {
                PptPl2Sppt: 60,
                NvTempTarget: 85,
                NvDynamicBoost: 0,
                PptPl1Spl: 40,
            },
        ),
    },
    armoury_settings: {
        PanelOverdrive: 1,
    },
)"#;
        let v = parse_asusd_ron_tunings(fixture);
        assert_eq!(v["ac"]["balanced"]["enabled"], false);
        assert_eq!(v["ac"]["balanced"]["values"]["pl1"], 35);
        assert_eq!(v["ac"]["balanced"]["values"]["temp"], 80);
        assert_eq!(v["ac"]["quiet"]["enabled"], true);
        assert_eq!(v["ac"]["quiet"]["values"]["pl2"], 70);
        assert_eq!(v["dc"]["quiet"]["values"]["boost"], 0);
        assert_eq!(v["dc"]["quiet"]["values"]["temp"], 85);
        assert!(v["dc"]["balanced"]["values"].as_object().unwrap().is_empty());
    }

    #[test]
    fn parser_armoury_list_somente_leitura() {
        let fixture = "[WARN  rog_dbus] Multiple asusd interfaces devices found\ncharge_mode:\n  current: [0,(1),2]\n\nnv_dynamic_boost:\n  current: 5..[25]..25\n  default: 25\n\npanel_overdrive:\n  current: [0,(1)]\n";
        let v = parse_armoury_list_output(fixture);
        assert!(v.get("charge_mode").is_some());
        assert!(v.get("nv_dynamic_boost").is_some());
        assert!(v.get("panel_overdrive").is_some());
        assert_eq!(v["panel_overdrive"]["current"], "[0,(1)]");
        assert_eq!(v["nv_dynamic_boost"]["default"], "25");
        assert!(parse_armoury_list_output("sem atributos").as_object().unwrap().is_empty());
    }
}
