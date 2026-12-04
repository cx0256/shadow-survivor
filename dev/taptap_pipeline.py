#!/usr/bin/env python3
"""Unified TapTap Maker MCP (0.0.42+) & TapTap CLI integration pipeline for Shadow Survivors."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parents[1]
WORKSPACE_ROOT = PROJECT_ROOT.parent


def _parse_semver(version: str) -> tuple[tuple[int, int, int], int, str]:
    core, _, pre = version.strip().partition("-")
    parts = [int(x) if x.isdigit() else 0 for x in (core.split(".") + ["0", "0", "0"])[:3]]
    return (parts[0], parts[1], parts[2]), (0 if pre else 1), pre


def resolve_node() -> Path:
    candidates = [
        Path(os.environ.get("LOCALAPPDATA", "")) / "Author Software" / "nvm" / "installs" / "v22.23.4" / "node.exe",
        Path.home() / ".cache" / "codex-runtimes" / "codex-primary-runtime" / "dependencies" / "node" / "bin" / "node.exe",
    ]
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    from shutil import which

    found = which("node")
    if found:
        return Path(found)
    raise FileNotFoundError("Could not locate node.exe for TapTap Maker runtime.")


def resolve_maker_runtime() -> tuple[str, Path]:
    runtime_root = Path.home() / ".taptap-maker" / "mcp-runtime"
    if not runtime_root.is_dir():
        raise FileNotFoundError(f"Missing TapTap Maker runtime directory: {runtime_root}")
    versions: list[tuple[tuple[tuple[int, int, int], int, str], str, Path]] = []
    for child in runtime_root.iterdir():
        maker_js = child / "dist" / "maker.js"
        if child.is_dir() and maker_js.is_file():
            versions.append((_parse_semver(child.name), child.name, maker_js))
    if not versions:
        raise FileNotFoundError(f"No valid maker.js found under {runtime_root}")
    versions.sort(key=lambda item: item[0])
    _, ver, path = versions[-1]
    return ver, path


def resolve_tap_cli() -> Path | None:
    nvm_cli = Path(os.environ.get("LOCALAPPDATA", "")) / "Author Software" / "nvm" / "installs" / "v22.23.4" / "node_modules" / "@taptap" / "cli" / "bin" / "taptap-cli-windows-amd64.exe"
    if nvm_cli.is_file():
        return nvm_cli
    npx_root = Path(os.environ.get("LOCALAPPDATA", "")) / "npm-cache" / "_npx"
    if npx_root.is_dir():
        matches = sorted(
            npx_root.glob("*/node_modules/@taptap/cli/bin/taptap-cli-windows-amd64.exe"),
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        if matches:
            return matches[0]
    from shutil import which

    found = which("taptap-cli")
    return Path(found) if found else None


def run_maker(args: list[str], timeout: int = 180) -> dict[str, Any]:
    node = resolve_node()
    _, maker_js = resolve_maker_runtime()
    cmd = [str(node), str(maker_js), *args]
    proc = subprocess.run(
        cmd,
        cwd=str(PROJECT_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    stdout = proc.stdout.strip()
    for line in reversed(stdout.splitlines()):
        line = line.strip()
        if line.startswith("{") and line.endswith("}"):
            try:
                payload = json.loads(line)
                payload["_exit_code"] = proc.returncode
                return payload
            except json.JSONDecodeError:
                continue
    return {
        "ok": proc.returncode == 0,
        "_exit_code": proc.returncode,
        "stdout": stdout,
        "stderr": proc.stderr.strip(),
    }


def cmd_doctor(_args: argparse.Namespace) -> int:
    ver, maker_js = resolve_maker_runtime()
    tap_cli = resolve_tap_cli()
    mcp_cfg_path = Path.home() / ".gemini" / "config" / "mcp_config.json"
    mcp_cfg_ok = False
    if mcp_cfg_path.is_file():
        try:
            cfg = json.loads(mcp_cfg_path.read_text(encoding="utf-8"))
            mcp_cfg_ok = "taptap-maker" in (cfg.get("mcpServers") or {})
        except Exception:
            mcp_cfg_ok = False

    doctor = run_maker(["doctor", "--target-dir", str(PROJECT_ROOT), "--json"])
    summary = {
        "maker_runtime_version": ver,
        "maker_entry": str(maker_js),
        "antigravity_mcp_configured": mcp_cfg_ok,
        "taptap_cli": str(tap_cli) if tap_cli else None,
        "auth": doctor.get("auth"),
        "python": {
            "version": (doctor.get("python") or {}).get("version"),
            "status": (doctor.get("python") or {}).get("status"),
            "warning": (doctor.get("python") or {}).get("warning"),
        },
        "lua_lsp": (doctor.get("lua_lsp") or {}).get("status"),
        "agents_policy": (doctor.get("agents_policy") or {}).get("status"),
        "dev_kit_version": ((doctor.get("dev_kit") or {}).get("installedVersion") or {}).get("version"),
        "dev_kit_update_available": (doctor.get("dev_kit_update") or {}).get("updateAvailable"),
        "project_status": (doctor.get("project_initialization") or {}).get("status"),
    }
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0 if summary["antigravity_mcp_configured"] and summary["agents_policy"] == "current" else 1


def resolve_urhox_runtime() -> Path | None:
    install_json = Path.home() / ".taptap-maker" / "runtime" / "installation.json"
    if install_json.is_file():
        try:
            data = json.loads(install_json.read_text(encoding="utf-8"))
            exe = data.get("executable")
            if exe and Path(exe).is_file():
                return Path(exe)
        except Exception:
            pass
    runtime_root = Path.home() / ".taptap-maker" / "runtime"
    if runtime_root.is_dir():
        matches = sorted(runtime_root.glob("runtime-*/UrhoXRuntime.exe"), key=lambda p: p.stat().st_mtime, reverse=True)
        if matches:
            return matches[0]
    local_cli = PROJECT_ROOT / ".cli" / "UrhoXRuntime.exe"
    return local_cli if local_cli.is_file() else None


def cmd_validate(args: argparse.Namespace) -> int:
    engine = resolve_urhox_runtime()
    if not engine or not engine.is_file():
        print("Missing headless UrhoXRuntime.exe (checked ~/.taptap-maker/runtime/installation.json and .cli/)", file=sys.stderr)
        return 1

    suites = [
        ("qa/Iteration.lua", 390, 844),
        ("qa/Iteration.lua", 568, 320),
        ("qa/Iteration.lua", 1920, 1080),
        ("qa/RewardAdRules.lua", 390, 844),
        ("qa/AnalyticsRules.lua", 390, 844),
        ("qa/Phase2Rules.lua", 390, 844),
        ("qa/Phase3Rules.lua", 390, 844),
        ("qa/Phase4Rules.lua", 390, 844),
    ]
    refactor_suite = PROJECT_ROOT / "scripts" / "qa" / "Refactor2Rules.lua"
    if refactor_suite.is_file():
        suites.extend([
            ("qa/Refactor2Rules.lua", 390, 844),
            ("qa/Refactor2Rules.lua", 1920, 1080),
        ])
    pipeline3_suite = PROJECT_ROOT / "scripts" / "qa" / "Pipeline3Rules.lua"
    if pipeline3_suite.is_file():
        suites.extend([
            ("qa/Pipeline3Rules.lua", 390, 844),
            ("qa/Pipeline3Rules.lua", 1920, 1080),
        ])
    if args.quick:
        suites = [s for s in suites if s[1] == 390]

    results = []
    with tempfile.TemporaryDirectory(prefix="shadow-validate-") as tmp:
        tmp_dir = Path(tmp)
        for idx, (script, w, h) in enumerate(suites, start=1):
            report_path = tmp_dir / f"report-{idx}.json"
            cmd = [
                str(engine),
                script,
                f"-tapcode_dir={PROJECT_ROOT}",
                "-tool_mode",
                "-graphicsheadless",
                "-nosound",
                "-validate",
                "-validate-frames=15",
                "-validate-timeout=60",
                f"-validate-output={report_path}",
                "-x",
                str(w),
                "-y",
                str(h),
            ]
            proc = subprocess.run(
                cmd,
                cwd=str(PROJECT_ROOT),
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=90,
            )
            lua_errors = -1
            result_str = "FAIL"
            if report_path.is_file():
                rep = json.loads(report_path.read_text(encoding="utf-8"))
                result_str = str(rep.get("result", ""))
                summary_obj = rep.get("summary") or {}
                lua_errors = int(summary_obj.get("lua_errors", rep.get("lua_errors", -1)))
            ok = proc.returncode == 0 and result_str == "PASS" and lua_errors == 0
            results.append({"suite": script, "size": f"{w}x{h}", "ok": ok, "lua_errors": lua_errors})
            if not ok:
                print(json.dumps({"failed": results[-1], "stdout_tail": proc.stdout[-1200:], "stderr_tail": proc.stderr[-800:]}, ensure_ascii=False, indent=2))
                return 1
    print(json.dumps({"ok": True, "passed": len(results), "results": results}, ensure_ascii=False, indent=2))
    return 0


def cmd_check_metas(_args: argparse.Namespace) -> int:
    missing: list[str] = []
    for folder in ("assets", "scripts"):
        root = PROJECT_ROOT / folder
        if not root.is_dir():
            continue
        for file in root.rglob("*"):
            if not file.is_file() or file.name.endswith(".meta") or file.name.startswith("."):
                continue
            if folder == "assets":
                meta = Path(str(file) + ".meta")
                if not meta.is_file():
                    missing.append(file.relative_to(PROJECT_ROOT).as_posix())
    print(json.dumps({"ok": len(missing) == 0, "missing_asset_metas": missing}, ensure_ascii=False, indent=2))
    return 0 if not missing else 1


def cmd_project_check(_args: argparse.Namespace) -> int:
    res = run_maker(["project-check", "collect", "--target-dir", str(PROJECT_ROOT), "--json"], timeout=120)
    facts = res.get("facts") or {}
    summary = {
        "ok": bool(res.get("factsRevision")),
        "factsRevision": res.get("factsRevision"),
        "resultRevision": res.get("resultRevision"),
        "lua_files": len((facts.get("lua") or {}).get("files") or []),
        "asset_files": len((facts.get("assets") or {}).get("assets") or []),
    }
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0 if summary["ok"] else 1


def cmd_mcp_smoke(_args: argparse.Namespace) -> int:
    mcp_cfg_path = Path.home() / ".gemini" / "config" / "mcp_config.json"
    cfg = json.loads(mcp_cfg_path.read_text(encoding="utf-8"))
    server = cfg["mcpServers"]["taptap-maker"]
    cmd = [server["command"], *server.get("args", [])]
    env = {**os.environ, **server.get("env", {})}
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=env,
    )
    try:
        init_req = json.dumps({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {
                "protocolVersion": "2024-11-05",
                "capabilities": {},
                "clientInfo": {"name": "taptap-pipeline-smoke", "version": "2.0.0"},
            },
        }) + "\n"
        inited = json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n"
        list_req = json.dumps({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}}) + "\n"
        assert proc.stdin is not None and proc.stdout is not None
        proc.stdin.write(init_req + inited + list_req)
        proc.stdin.flush()

        server_info = {}
        tools_count = 0
        for _ in range(12):
            line = proc.stdout.readline()
            if not line:
                break
            line = line.strip()
            if not line.startswith("{"):
                continue
            msg = json.loads(line)
            if msg.get("id") == 1:
                server_info = (msg.get("result") or {}).get("serverInfo") or {}
            elif msg.get("id") == 2:
                tools = ((msg.get("result") or {}).get("tools")) or []
                tools_count = len(tools)
                break
        ok = bool(server_info.get("version")) and tools_count > 0
        print(json.dumps({"ok": ok, "serverInfo": server_info, "tools_count": tools_count}, ensure_ascii=False, indent=2))
        return 0 if ok else 1
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except Exception:
            proc.kill()


def cmd_git_sync(_args: argparse.Namespace) -> int:
    res = run_maker(["git", "sync", "--target-dir", str(PROJECT_ROOT)], timeout=120)
    print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0 if res.get("_exit_code", 1) == 0 else 1


def cmd_build(_args: argparse.Namespace) -> int:
    exclude_path = PROJECT_ROOT / ".git" / "info" / "exclude"
    if exclude_path.parent.is_dir():
        existing = exclude_path.read_text(encoding="utf-8") if exclude_path.is_file() else ""
        extra_rules = ["__pycache__/", "*.pyc", ".agents/"]
        missing_rules = [r for r in extra_rules if r not in existing]
        if missing_rules:
            exclude_path.write_text(existing.rstrip() + "\n" + "\n".join(missing_rules) + "\n", encoding="utf-8")
    run_maker(["git", "sync", "--target-dir", str(PROJECT_ROOT)], timeout=90)
    res = run_maker(["build", "--target-dir", str(PROJECT_ROOT), "--json"], timeout=300)
    print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0 if res.get("_exit_code", 1) == 0 else 1


def cmd_qrcode(args: argparse.Namespace) -> int:
    cli_args = ["qrcode", "--target-dir", str(PROJECT_ROOT)]
    if args.orientation:
        cli_args.extend(["--confirmed-screen-orientation", args.orientation])
    cli_args.append("--json")
    res = run_maker(cli_args, timeout=120)
    print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0 if res.get("_exit_code", 1) == 0 else 1


def cmd_compile_assets(_args: argparse.Namespace) -> int:
    scripts = [
        PROJECT_ROOT / "dev" / "compile_ldtk.py",
        PROJECT_ROOT / "dev" / "build_pixel_atlas.py",
        PROJECT_ROOT / ".gemini" / "skills" / "game-docs" / "scripts" / "check_docs.py",
    ]
    for idx, script in enumerate(scripts):
        if not script.is_file():
            print(f"Missing studio script: {script}", file=sys.stderr)
            return 1
        cmd = [sys.executable, str(script)]
        if script.name == "check_docs.py":
            cmd.append(str(PROJECT_ROOT / "design"))
        proc = subprocess.run(cmd, cwd=str(PROJECT_ROOT), text=True, encoding="utf-8", errors="replace")
        if proc.returncode != 0:
            return proc.returncode
    return 0


def cmd_balance(args: argparse.Namespace) -> int:
    sim = PROJECT_ROOT / "dev" / "balance_sim.py"
    cmd = [sys.executable, str(sim), "--runs", str(args.runs)]
    proc = subprocess.run(cmd, cwd=str(PROJECT_ROOT), text=True, encoding="utf-8", errors="replace")
    return proc.returncode


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Shadow Survivors TapTap Maker 0.0.42+ workflow CLI")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("doctor", help="Inspect Maker 0.0.42 runtime, MCP config, Dev-Kit, and CLI health")
    p_val = sub.add_parser("validate", help="Run headless UrhoX regression suites")
    p_val.add_argument("--quick", action="store_true", help="Run 390x844 mobile suites only")
    sub.add_parser("check-metas", help="Check all binary assets under assets/ have .meta files")
    sub.add_parser("project-check", help="Run Maker 0.0.42 project-check collect snapshot")
    sub.add_parser("mcp-smoke", help="Verify MCP stdio handshake and tools/list via mcp_config.json")
    sub.add_parser("git-sync", help="Fetch and sync with Maker origin/main")
    sub.add_parser("build", help="Sync, push, and build current project on TapTap Maker")
    p_qr = sub.add_parser("qrcode", help="Generate latest Spark test QR code")
    p_qr.add_argument("--orientation", choices=["landscape", "portrait"], default=None)
    sub.add_parser("compile-assets", help="Compile LDtk arenas, pack PNG sprite atlas, and verify design docs")
    p_bal = sub.add_parser("balance", help="Run quantitative TTK, economy, and Monte-Carlo balance gate")
    p_bal.add_argument("--runs", type=int, default=1000)
    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    dispatch = {
        "doctor": cmd_doctor,
        "validate": cmd_validate,
        "check-metas": cmd_check_metas,
        "project-check": cmd_project_check,
        "mcp-smoke": cmd_mcp_smoke,
        "git-sync": cmd_git_sync,
        "build": cmd_build,
        "qrcode": cmd_qrcode,
        "compile-assets": cmd_compile_assets,
        "balance": cmd_balance,
    }
    return dispatch[args.command](args)


if __name__ == "__main__":
    raise SystemExit(main())
