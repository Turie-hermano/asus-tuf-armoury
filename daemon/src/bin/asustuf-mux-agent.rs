//! asustuf-mux-agent — entrada privilegiada ESTREITA para o MUX experimental.
//!
//! Interface fixa (sem --root, sem flags extras, sem caminhos/outros subcomandos):
//!   asustuf-mux-agent status
//!   asustuf-mux-agent switch dgpu|igpu
//!   asustuf-mux-agent gpu-mode set ultimate|standard|eco|optimized
//!   asustuf-mux-agent auto-mux dgpu|igpu
//!
//! Toda mutação exige root (pkexec/polkit) e consentimento root-owned válido
//! em /var/lib/asustuf/mux-consent.json, além de DMI FX507VV exato. Operações
//! que trocam o painel ou ativam Otimizado também exigem
//! driver/bin/asustuf-mux-compat assert rc=0 (kern/ABI) a cada chamada; o
//! fallback ABI apenas diagnostica e nunca libera. Depois do precheck, o
//! agente delega ao helper geral (como root) com argumentos fixos. Nunca troca
//! MUX pelo firmware, nunca faz insmod e nunca aceita caminhos do usuário.
//! A regra polkit só libera sem senha estes comandos exatos.

use asustuf_core::mux;
use serde_json::{json, Value};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

fn is_root() -> bool {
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

/// Raiz derivada do próprio executável (root-owned no host); ignora variáveis
/// de ambiente como ASUSTUF_ROOT/ASUSTUF_DRIVER_ROOT.
fn trusted_root() -> PathBuf {
    if let Ok(exe) = env::current_exe() {
        for anc in exe.ancestors().skip(1).take(5) {
            if anc.join("bin/asustuf-gamevisual").is_file()
                || anc.join("gamevisual/index.json").is_file()
            {
                return anc.to_path_buf();
            }
        }
    }
    PathBuf::from("/usr/local/lib/asustuf-armoury")
}

fn helper_bin(root: &Path) -> Option<PathBuf> {
    if let Ok(exe) = env::current_exe() {
        let sibling = exe.with_file_name("asustuf-helper");
        if sibling.is_file() {
            return Some(sibling);
        }
    }
    for c in [
        root.join("daemon/target/release/asustuf-helper"),
        root.join("bin/asustuf-helper"),
    ] {
        if c.is_file() {
            return Some(c);
        }
    }
    None
}

/// Delega ao helper geral como root com argumentos FIXOS (sem flags extras),
/// usando a raiz confiável derivada deste executável e ambiente sanitizado.
fn delegate_helper(root: &Path, args: &[&str]) -> Value {
    let Some(helper) = helper_bin(root) else {
        return json!({
            "ok": false,
            "code": "MUX_AGENT_HELPER_MISSING",
            "error": "asustuf-helper não encontrado ao lado do agente",
        });
    };
    let root_s = root.to_string_lossy().to_string();
    let mut full: Vec<&str> = vec!["--root", root_s.as_str()];
    full.extend_from_slice(args);
    let (rc, out, err) = asustuf_core::cmd_output_sanitized(
        helper.to_string_lossy().as_ref(),
        &full,
        &[],
        &["ASUSTUF_ROOT", "ASUSTUF_DRIVER_ROOT", "ASUSTUF_MUX_TEST_"],
    );
    match serde_json::from_str::<Value>(out.trim()) {
        Ok(mut v) => {
            if rc != 0 {
                if let Some(obj) = v.as_object_mut() {
                    obj.insert("ok".into(), Value::Bool(false));
                    obj.entry("rc").or_insert_with(|| json!(rc));
                }
            }
            if let Some(obj) = v.as_object_mut() {
                obj.insert("via".into(), json!("asustuf-mux-agent"));
            }
            v
        }
        Err(e) => json!({
            "ok": false,
            "code": "MUX_AGENT_HELPER_INVALID",
            "error": format!("resposta inválida do helper: {e}"),
            "rc": rc,
            "stdout": out.trim(),
            "stderr": err.trim(),
        }),
    }
}

fn needs_root_error(action: &str) -> Value {
    json!({
        "ok": false,
        "code": "MUX_AGENT_NEEDS_ROOT",
        "error": format!("asustuf-mux-agent {action} exige execução privilegiada via pkexec/polkit"),
    })
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let root = trusted_root();
    let out: Value = match mux::parse_agent_args(&args) {
        Err(e) => e,
        Ok(mux::AgentCommand::Status) => mux::agent_status(&root, true),
        Ok(mux::AgentCommand::Switch(target)) => {
            if !is_root() {
                needs_root_error("switch")
            } else {
                mux::mux_switch_authorized(&root, &target, false, false, true)
            }
        }
        Ok(mux::AgentCommand::GpuModeSet(mode)) => {
            if !is_root() {
                needs_root_error("gpu-mode set")
            } else {
                let pre = mux::agent_gpu_mode_precheck(&root, &mode, true);
                if pre.get("ok").and_then(|v| v.as_bool()) != Some(true) {
                    pre
                } else {
                    let mut r = delegate_helper(&root, &["gpu-mode", "set", &mode]);
                    if let Some(obj) = r.as_object_mut() {
                        obj.entry("precheck").or_insert(pre);
                    }
                    r
                }
            }
        }
        Ok(mux::AgentCommand::AutoMux(target)) => {
            if !is_root() {
                needs_root_error("auto-mux")
            } else {
                let pre = mux::agent_auto_mux_precheck(&root, &target, true);
                if pre.get("ok").and_then(|v| v.as_bool()) != Some(true) {
                    pre
                } else {
                    let mut r = delegate_helper(&root, &["gpu-mode", "auto-mux", &target]);
                    if let Some(obj) = r.as_object_mut() {
                        obj.entry("precheck").or_insert(pre);
                    }
                    r
                }
            }
        }
    };
    println!(
        "{}",
        serde_json::to_string_pretty(&out).unwrap_or_else(|_| "{}".into())
    );
    let ok = out.get("ok").and_then(|v| v.as_bool()).unwrap_or(false);
    if !ok {
        std::process::exit(1);
    }
}
