///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    die(
      "Usage: basis_tool <validate-custom-root|gen-custom-root-pkg|patch-custom-root-host|gen-external-wrapper|check-ui-abi|select-sim|check-xcresult-summary|check-xcresult-tests|extract-xcresult-custom-root|extract-xcresult-goldens|now-ms|b64-encode|ack-get|ack-node-has|ack-node-get|ack-node-missing|ack-hud-get|ack-hud-selected-get|ack-hud-audit-has|ack-hud-audit-missing|validate-asset-uri|watch-snapshot|stage-assets> ...",
      code=2,
    )
  }
  match args[1] {
    "validate-custom-root" => {
      if args.length() != 4 {
        die(
          "Usage: basis_tool validate-custom-root <mbt-file> <fn-name>",
          code=2,
        )
      }
      cmd_validate_custom_root(args[2], args[3])
    }
    "gen-custom-root-pkg" => {
      if args.length() != 4 {
        die(
          "Usage: basis_tool gen-custom-root-pkg <root.mbt> <out.pkg>",
          code=2,
        )
      }
      cmd_gen_custom_root_pkg(args[2], args[3])
    }
    "patch-custom-root-host" => {
      if args.length() != 5 {
        die(
          "Usage: basis_tool patch-custom-root-host <moon.pkg> <entry.mbt> <fn-name>",
          code=2,
        )
      }
      cmd_patch_custom_root_host(args[2], args[3], args[4])
    }
    "gen-external-wrapper" => {
      if args.length() != 7 {
        die(
          "Usage: basis_tool gen-external-wrapper <basis_root> <ext_mod> <entry_pkg> <entry_fn> <wrapper_dir>",
          code=2,
        )
      }
      cmd_gen_external_wrapper(args[2], args[3], args[4], args[5], args[6])
    }
    "check-ui-abi" => {
      if args.length() != 8 {
        die(
          "Usage: basis_tool check-ui-abi <ui_native_dir> <platform> <archive_nm> <gen_nm> <host_nm> <roundtrip_nm>",
          code=2,
        )
      }
      cmd_check_ui_abi(args[2], args[3], args[4], args[5], args[6], args[7])
    }
    "select-sim" =>
      if args.length() == 3 && args[2] == "--info" {
        cmd_select_sim(true, "-")
      } else if args.length() == 4 && args[2] == "--info" {
        cmd_select_sim(true, args[3])
      } else if args.length() == 2 {
        cmd_select_sim(false, "-")
      } else if args.length() == 3 {
        cmd_select_sim(false, args[2])
      } else {
        die("Usage: basis_tool select-sim [--info] [json-file|-]", code=2)
      }
    "check-xcresult-summary" =>
      if args.length() == 2 {
        cmd_check_xcresult_summary("-")
      } else if args.length() == 3 {
        cmd_check_xcresult_summary(args[2])
      } else {
        die("Usage: basis_tool check-xcresult-summary [json-file|-]", code=2)
      }
    "check-xcresult-tests" => {
      if args.length() != 4 && args.length() != 5 {
        die(
          "Usage: basis_tool check-xcresult-tests <0|1> <nm-symbols-file> [tests-json|-]",
          code=2,
        )
      }
      let json_path = if args.length() == 5 { args[4] } else { "-" }
      cmd_check_xcresult_tests(args[2], args[3], json_path)
    }
    "extract-xcresult-custom-root" => {
      if args.length() != 3 && args.length() != 4 {
        die(
          "Usage: basis_tool extract-xcresult-custom-root <0|1> [log-json|-]",
          code=2,
        )
      }
      let json_path = if args.length() == 4 { args[3] } else { "-" }
      cmd_extract_xcresult_custom_root(args[2], json_path)
    }
    "extract-xcresult-goldens" => {
      if args.length() != 5 && args.length() != 6 {
        die(
          "Usage: basis_tool extract-xcresult-goldens <out1> <out2> <out3> [log-json|-]",
          code=2,
        )
      }
      let json_path = if args.length() == 6 { args[5] } else { "-" }
      cmd_extract_xcresult_goldens(args[2], args[3], args[4], json_path)
    }
    "now-ms" => {
      if args.length() != 2 {
        die("Usage: basis_tool now-ms", code=2)
      }
      cmd_now_ms()
    }
    "b64-encode" => {
      if args.length() != 2 && args.length() != 3 {
        die("Usage: basis_tool b64-encode [file|-]", code=2)
      }
      let in_path = if args.length() == 3 { args[2] } else { "-" }
      cmd_b64_encode(in_path)
    }
    "ack-get" => {
      if args.length() != 4 {
        die("Usage: basis_tool ack-get <json-file|-> <field>", code=2)
      }
      cmd_ack_get(args[2], args[3])
    }
    "ack-node-has" => {
      if args.length() != 6 {
        die(
          "Usage: basis_tool ack-node-has <json-file|-> <label> <field> <expected>",
          code=2,
        )
      }
      cmd_ack_node_has(args[2], args[3], args[4], args[5])
    }
    "ack-node-get" => {
      if args.length() != 5 {
        die(
          "Usage: basis_tool ack-node-get <json-file|-> <label> <field>",
          code=2,
        )
      }
      cmd_ack_node_get(args[2], args[3], args[4])
    }
    "ack-node-missing" => {
      if args.length() != 4 {
        die(
          "Usage: basis_tool ack-node-missing <json-file|-> <label>",
          code=2,
        )
      }
      cmd_ack_node_missing(args[2], args[3])
    }
    "ack-hud-get" => {
      if args.length() != 4 {
        die("Usage: basis_tool ack-hud-get <json-file|-> <field>", code=2)
      }
      cmd_ack_hud_get(args[2], args[3])
    }
    "ack-hud-selected-get" => {
      if args.length() != 4 {
        die(
          "Usage: basis_tool ack-hud-selected-get <json-file|-> <field>",
          code=2,
        )
      }
      cmd_ack_hud_selected_get(args[2], args[3])
    }
    "ack-hud-audit-has" => {
      if args.length() != 4 {
        die(
          "Usage: basis_tool ack-hud-audit-has <json-file|-> <label>",
          code=2,
        )
      }
      cmd_ack_hud_audit_has(args[2], args[3])
    }
    "ack-hud-audit-missing" => {
      if args.length() != 4 {
        die(
          "Usage: basis_tool ack-hud-audit-missing <json-file|-> <label>",
          code=2,
        )
      }
      cmd_ack_hud_audit_missing(args[2], args[3])
    }
    "validate-asset-uri" => {
      if args.length() != 3 {
        die("Usage: basis_tool validate-asset-uri <asset://...>", code=2)
      }
      cmd_validate_asset_uri(args[2])
    }
    "watch-snapshot" => {
      if args.length() < 4 {
        die(
          "Usage: basis_tool watch-snapshot <src|assets|all> <path>...",
          code=2,
        )
      }
      let paths : Array[String] = []
      for i = 3; i < args.length(); i = i + 1 {
        paths.push(args[i])
      }
      cmd_watch_snapshot(args[2], paths)
    }
    "stage-assets" => {
      if args.length() != 4 {
        die("Usage: basis_tool stage-assets <src-dir> <dst-dir>", code=2)
      }
      cmd_stage_assets(args[2], args[3])
    }
    other => die("Unknown basis_tool subcommand: \{other}", code=2)
  }
}
