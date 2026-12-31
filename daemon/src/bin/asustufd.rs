//! asustufd - daemon de sessão (D-Bus) da central de controle ASUS TUF.
//!
//! Serviço: org.asustuf.Control
//! Objeto:  /org/asustuf/Control
//! Todos os métodos retornam JSON em string para simplificar a UI e os testes.

use asustuf_core::*;
use std::path::PathBuf;
use zbus::interface;

struct Control {
    root: PathBuf,
}

#[interface(name = "org.asustuf.Control")]
impl Control {
    #[zbus(name = "Ping")]
    fn ping(&self) -> String {
        "pong".to_string()
    }

    #[zbus(name = "GetStatus")]
    fn get_status(&self) -> String {
        status_snapshot(&self.root, false).to_string()
    }

    #[zbus(name = "GetMonitoring")]
    fn get_monitoring(&self) -> String {
        let mut snap = status_snapshot(&self.root, false);
        snap["gamevisual"] = serde_json::json!({"ok": true, "skipped": true});
        snap["cardwire"] = serde_json::json!({"skipped": true});
        snap.to_string()
    }

    #[zbus(name = "CheckWake")]
    fn check_wake(&self) -> String {
        wake_checks(false).to_string()
    }

    #[zbus(name = "GetAudio")]
    fn get_audio(&self) -> String {
        audio_runtime().to_string()
    }

    #[zbus(name = "LoadAudioPreset")]
    fn load_audio_preset(&self, preset: String) -> String {
        audio_load_preset(&preset).to_string()
    }

    #[zbus(name = "SetAudioBypass")]
    fn set_audio_bypass(&self, enable_bypass: bool) -> String {
        audio_set_bypass(enable_bypass).to_string()
    }

    #[zbus(name = "ListGameVisualModes")]
    fn list_gamevisual_modes(&self) -> String {
        gamevisual_modes(&self.root).to_string()
    }

    #[zbus(name = "ApplyGameVisual")]
    fn apply_gamevisual(&self, mode: String, tradeoff: String) -> String {
        gamevisual_apply(&self.root, &mode, &tradeoff).to_string()
    }

    #[zbus(name = "RevertGameVisual")]
    fn revert_gamevisual(&self) -> String {
        gamevisual_revert(&self.root).to_string()
    }

    #[zbus(name = "CheckUpdates")]
    fn check_updates(&self) -> String {
        check_updates().to_string()
    }

    #[zbus(name = "SetDisplayRefresh")]
    fn set_display_refresh(&self, target: String) -> String {
        display_set_refresh(&self.root, &target).to_string()
    }

    #[zbus(name = "ApplyEcoRefresh")]
    fn apply_eco_refresh(&self) -> String {
        eco_refresh_apply(&self.root).to_string()
    }

    #[zbus(name = "GetMemoryProcesses")]
    fn get_memory_processes(&self) -> String {
        processes::memory_processes().to_string()
    }

    #[zbus(name = "GetGpuProcesses")]
    fn get_gpu_processes(&self) -> String {
        let power = nvidia_power();
        let state = power.get("power_state").and_then(|v| v.as_str()).unwrap_or("");
        if state.eq_ignore_ascii_case("d3cold") {
            return serde_json::json!({
                "ok": true,
                "available": false,
                "processes": [],
                "error": "A RTX 4060 está em economia máxima; processos da GPU não são consultados."
            }).to_string();
        }
        processes::gpu_processes().to_string()
    }

    #[zbus(name = "ReleaseProcesses")]
    fn release_processes(&self, pids_csv: String) -> String {
        let pids: Vec<i64> = pids_csv
            .split(',')
            .filter_map(|s| s.trim().parse::<i64>().ok())
            .collect();
        processes::kill_processes(&pids).to_string()
    }

    #[zbus(name = "SetTouchpad")]
    fn set_touchpad(&self, enabled: bool) -> String {
        touchpad_set(enabled).to_string()
    }

    #[zbus(name = "GetInstalledGames")]
    fn get_installed_games(&self) -> String {
        installed_games_list(&self.root).to_string()
    }

    #[zbus(name = "GetAddedGames")]
    fn get_added_games(&self) -> String {
        added_games_read().to_string()
    }

    #[zbus(name = "SaveAddedGames")]
    fn save_added_games(&self, payload: String) -> String {
        added_games_save(&payload).to_string()
    }

    #[zbus(name = "DetectAddedGames")]
    fn detect_added_games(&self) -> String {
        added_games_running(&self.root).to_string()
    }
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut root = root_dir();
    let args: Vec<String> = std::env::args().collect();
    let mut i = 1;
    while i < args.len() {
        match args[i].as_str() {
            "--root" if i + 1 < args.len() => {
                root = PathBuf::from(&args[i + 1]);
                i += 2;
            }
            "--version" => {
                println!("asustufd {}", env!("CARGO_PKG_VERSION"));
                return Ok(());
            }
            "--help" | "-h" => {
                println!("Uso: asustufd [--root DIR] [--version]");
                return Ok(());
            }
            other => {
                eprintln!("argumento desconhecido: {other}");
                std::process::exit(2);
            }
        }
    }
    let root = std::fs::canonicalize(&root).unwrap_or(root);
    let control = Control { root: root.clone() };
    let _conn = zbus::connection::Builder::session()?
        .name("org.asustuf.Control")?
        .serve_at("/org/asustuf/Control", control)?
        .build()
        .await?;
    println!(
        "asustufd {} pronto em org.asustuf.Control /org/asustuf/Control (root={})",
        env!("CARGO_PKG_VERSION"),
        root.display()
    );
    use std::io::Write;
    let _ = std::io::stdout().flush();

    // Watcher de 60 Hz no modo Eco: aplica/restaura a taxa do painel na
    // sessão do usuário quando o estado Eco muda (cardwire Integrated/D3cold ou
    // política AC↔bateria), sem depender de ação da UI. Só chama o
    // kscreen-doctor quando o alvo muda; quando a regra é desligada, restaura
    // a taxa máxima se o painel estava em 60 Hz por causa desta regra.
    let root_bg = root.clone();
    std::thread::spawn(move || {
        let mut last: Option<&'static str> = None;
        loop {
            let desired = eco_refresh_desired_target();
            match desired {
                Some(target) => {
                    if last != Some(target) {
                        let r = eco_refresh_apply(&root_bg);
                        if r["ok"] == true {
                            last = Some(target);
                        }
                    }
                }
                None => {
                    if last == Some("60") {
                        let _ = display_set_refresh(&root_bg, "max");
                    }
                    last = None;
                }
            }
            std::thread::sleep(std::time::Duration::from_millis(1500));
        }
    });

    let mut sigterm = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())?;
    tokio::select! {
        _ = tokio::signal::ctrl_c() => {},
        _ = sigterm.recv() => {},
        _ = std::future::pending::<()>() => {},
    }
    Ok(())
}
