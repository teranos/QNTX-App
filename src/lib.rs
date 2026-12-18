// Library entry point for mobile platforms (iOS/Android)
// Desktop builds use src/main.rs directly

// iOS-specific features (biometrics, permissions, etc.)
#[cfg(target_os = "ios")]
mod ios;

// The phone's power state, sent to Sentry.
#[cfg(target_os = "ios")]
mod power;

// Android-specific features (biometrics, permissions, etc.)
#[cfg(target_os = "android")]
mod android;

// For mobile platforms, we need to export the app initialization
// Desktop continues to use the main.rs binary

// The entry point answers to nobody, so a Tauri that will not run ends the
// process with the reason on stderr, which iOS keeps in the device log.
fn ran(result: tauri::Result<()>) {
    if let Err(err) = result {
        eprintln!("tauri application did not run: {err}");
        sacred_error::report::failed(&err);
        // exit runs no destructors, so the guard never flushes; this does.
        if !sacred_error::report::close(std::time::Duration::from_secs(2)) {
            eprintln!("the failure above did not reach sentry within 2s");
        }
        std::process::exit(1);
    }
}

// A DSN is an ingest key: it can only write, which is why it stands here as a
// literal, the way the node's does in am.toml. The release is the QNTX tag the
// workflow built from, so an event says which frontend it was carrying.
const SENTRY_DSN: &str = "https://a67b1d3869b2fadc7a314746a35039f4@o4511990405464064.ingest.de.sentry.io/4512033476902992";

// "so what if that dsn is our own node, and it forwards?"
// "no, im saying, it sits next to it, as a 2nd dsn, and we still send to sentry if we cant send to the node"
// 「[Opus 5.5] The node the build carries (QNTX_NODE, the same backend_url the page and the」
// 「[Opus 5.5] island are built with) keeps the app's errors first, as qntx-app, at its」
// 「[Opus 5.5] ix/sentry. Sentry gets an error only when the node does not take it.」
// 「[Opus 5.5] A build that names no node reports to Sentry alone.」
fn node_dsn(node: Option<&str>) -> String {
    let Some(base) = node.map(str::trim).filter(|n| !n.is_empty()) else {
        return String::new();
    };
    let Some((scheme, rest)) = base.split_once("://") else {
        return String::new();
    };
    if (scheme != "https" && scheme != "http") || rest.is_empty() || rest.contains('@') {
        return String::new();
    }
    format!("{scheme}://qntx-app@{}/ix/sentry/1", rest.trim_end_matches('/'))
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    let reporting = sacred_error::report::report(sacred_error::report::Reporting {
        node: node_dsn(option_env!("QNTX_NODE")),
        dsn: SENTRY_DSN.to_string(),
        release: Some(option_env!("QNTX_TAG").map_or_else(
            || concat!(env!("CARGO_PKG_NAME"), "@", env!("CARGO_PKG_VERSION")).to_string(),
            str::to_string,
        )),
        send_default_pii: true,
        ..Default::default()
    });
    let _reporting = match reporting {
        Ok(open) => Some(open),
        Err(why) => {
            eprintln!("the app reports nothing: {why}");
            None
        }
    };

    // Initialize platform-specific features
    #[cfg(target_os = "ios")]
    ios::init();

    #[cfg(target_os = "android")]
    android::init();

    // Build mobile app (no sidecar, no desktop-only features)
    #[cfg(target_os = "ios")]
    {
        ran(tauri::Builder::default()
            .plugin(tauri_plugin_shell::init())
            .plugin(tauri_plugin_opener::init())
            .plugin(tauri_plugin_notification::init())
            // qntx:// opened by Safari lands here as a deep-link://new-url event.
            .plugin(tauri_plugin_deep_link::init())
            // The ceremony in the system sheet, back without leaving the app.
            .plugin(sheet::init())
            // What the phone says about its power, read by `power::watch` below.
            .plugin(::power::init())
            .setup(|app| {
                power::watch(app.handle().clone());
                Ok(())
            })
            // The shake, and the snapshot it carries.
            .plugin(shake::init())
            .plugin(share::init())
            .invoke_handler(tauri::generate_handler![
                ios::ios_authenticate_biometric,
                ios::ios_biometric_available,
                ios::ios_request_permissions,
                ios::ios_device_info,
            ])
            .run(tauri::generate_context!()));
    }

    #[cfg(target_os = "android")]
    {
        // NOTE: tauri_plugin_notification requires POST_NOTIFICATIONS permission on Android 13+
        // Ensure android_request_permissions is called before sending notifications
        ran(tauri::Builder::default()
            .plugin(tauri_plugin_shell::init())
            .plugin(tauri_plugin_opener::init())
            .plugin(tauri_plugin_notification::init())
            .plugin(sheet::init())
            .plugin(shake::init())
            .plugin(share::init())
            .invoke_handler(tauri::generate_handler![
                android::android_authenticate_biometric,
                android::android_biometric_available,
                android::android_request_permissions,
                android::android_device_info,
            ])
            .run(tauri::generate_context!()));
    }

    // Fallback for other platforms (shouldn't be reached in practice)
    #[cfg(not(any(target_os = "ios", target_os = "android")))]
    {
        ran(tauri::Builder::default()
            .plugin(tauri_plugin_shell::init())
            .plugin(tauri_plugin_opener::init())
            .plugin(tauri_plugin_notification::init())
            .plugin(sheet::init())
            .plugin(shake::init())
            .plugin(share::init())
            .run(tauri::generate_context!()));
    }
}

#[cfg(test)]
mod tests {
    use super::node_dsn;

    #[test]
    fn the_node_is_its_ix_sentry_sent_as_qntx_app() {
        assert_eq!(node_dsn(Some("https://api.q.sbvh.nl")), "https://qntx-app@api.q.sbvh.nl/ix/sentry/1");
        assert_eq!(node_dsn(Some("https://api.q.sbvh.nl/")), "https://qntx-app@api.q.sbvh.nl/ix/sentry/1");
        assert_eq!(node_dsn(Some("http://localhost:8820")), "http://qntx-app@localhost:8820/ix/sentry/1");
    }

    #[test]
    fn no_node_is_sentry_alone() {
        for none in [None, Some(""), Some("  "), Some("api.q.sbvh.nl"), Some("ftp://x"), Some("https://"), Some("https://a@b")] {
            assert_eq!(node_dsn(none), "", "{none:?}");
        }
    }
}
