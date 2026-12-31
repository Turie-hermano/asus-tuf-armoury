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
}
