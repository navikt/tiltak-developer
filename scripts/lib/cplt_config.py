#!/usr/bin/env python3
"""Oppretter eller oppdaterer ~/.config/cplt/config.toml for tiltak-developer.

Kalles av scripts/setup-harness.sh. Se kommentarene der for argumentene.

🔴 Rød sone: styrer hvilke filer, porter og miljøvariabler cplt-sandboxen får.
"""
import datetime
import json
import re
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:
    print("NO_TOMLLIB")
    sys.exit(3)

(config_file, fresh_read_raw, fresh_write_raw, fresh_cache_exec_raw,
 ports_raw, required_write_raw, required_ports_raw,
 legacy_kubeconfig_path, agent) = sys.argv[1:10]

config_file = Path(config_file)
fresh_read = json.loads(fresh_read_raw)
fresh_write = json.loads(fresh_write_raw)
fresh_cache_exec = json.loads(fresh_cache_exec_raw)
ports = json.loads(ports_raw)
required_write = json.loads(required_write_raw)
required_ports = json.loads(required_ports_raw)

# Tilganger som fjernes fra en eksisterende config fordi de er bredere enn
# tiltak-developer trenger. Dette skriptet legger dem aldri til selv.
# - ~/.kube og ~/.kube/config: kubeconfig gir som regel cluster-admin-tilgang.
#   Se begrunnelsen i setup-harness.sh.
# - Foreldrekatalogen til tiltak-root: gir skrivetilgang til alle
#   søskenkataloger, for eksempel andre prosjekter ved siden av tiltak-developer.
LEGACY_READ_REMOVE = {str(Path.home() / ".kube"), legacy_kubeconfig_path}
tiltak_root = required_write[0] if required_write else None
LEGACY_WRITE_REMOVE = {str(Path(tiltak_root).parent)} if tiltak_root else set()


def serialize_string(value):
    return json.dumps(value)


def serialize_array(values):
    return "[" + ", ".join(serialize_string(v) for v in values) + "]"


def find_toplevel_section_span(text, section_name):
    """Find the (start, end) char span of a top-level `[section]` table's
    body, i.e. everything between its header line and the next line that
    starts a new table (`[...]`), or EOF. Returns None if not found."""
    header_pattern = re.compile(rf"(?m)^\[{re.escape(section_name)}\][ \t]*(#.*)?$")
    header_match = header_pattern.search(text)
    if not header_match:
        return None
    body_start = header_match.end()
    next_header = re.search(r"(?m)^\[", text[body_start:])
    body_end = body_start + next_header.start() if next_header else len(text)
    return body_start, body_end


def find_array_span(text, start, end, key):
    """Within text[start:end], find the char span of `key = [ ... ]`,
    respecting quoted strings so brackets inside path strings don't confuse
    the scan. Returns (key_start, array_end) or None if key not present as
    an array assignment."""
    key_pattern = re.compile(rf"(?m)^[ \t]*{re.escape(key)}[ \t]*=[ \t]*\[")
    match = key_pattern.search(text, start, end)
    if not match:
        return None
    depth = 0
    in_string = None
    i = match.end() - 1  # position of the opening '['
    while i < end:
        ch = text[i]
        if in_string:
            if ch == "\\" and in_string == '"':
                i += 2
                continue
            if ch == in_string:
                in_string = None
        elif ch == "#":
            # TOML-kommentar: resten av linjen skal ignoreres (en `]` i en
            # kommentar inne i en multiline-array skal ikke telle som
            # array-slutt). Hopp til neste linjeskift.
            newline = text.find("\n", i, end)
            i = end if newline == -1 else newline
            continue
        elif ch in ("'", '"'):
            in_string = ch
        elif ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
            if depth == 0:
                return match.start(), i + 1
        i += 1
    return None


def upsert_array(text, section_name, key, values):
    """Return text with `key = [...]` set to `values` inside `[section_name]`.
    Only the targeted key's array span is replaced; everything else in the
    file (comments, other keys, nested tables, unrelated sections) is left
    byte-for-byte untouched. Creates the section/key if missing."""
    span = find_toplevel_section_span(text, section_name)
    if span is None:
        addition = f"\n[{section_name}]\n{key} = {serialize_array(values)}\n"
        return text.rstrip("\n") + "\n" + addition

    body_start, body_end = span
    array_span = find_array_span(text, body_start, body_end, key)
    replacement = f"{key} = {serialize_array(values)}"
    if array_span is None:
        insertion_point = body_end
        # Insert right before the section's trailing blank line(s)/next header.
        prefix = text[:insertion_point]
        if not prefix.endswith("\n"):
            replacement = "\n" + replacement
        return text[:insertion_point] + replacement + "\n" + text[insertion_point:]

    key_start, array_end = array_span
    return text[:key_start] + replacement + text[array_end:]


def upsert_scalar(text, section_name, key, value):
    """Set a scalar key inside a TOML table, creating it if missing."""
    span = find_toplevel_section_span(text, section_name)
    replacement = f"{key} = {json.dumps(value)}"
    if span is None:
        addition = f"\n[{section_name}]\n{replacement}\n"
        return text.rstrip("\n") + "\n" + addition

    body_start, body_end = span
    key_pattern = re.compile(
        rf"(?m)^[ \t]*{re.escape(key)}[ \t]*=[^\n]*$"
    )
    match = key_pattern.search(text, body_start, body_end)
    if match is None:
        insertion_point = body_end
        prefix = text[:insertion_point]
        if not prefix.endswith("\n"):
            replacement = "\n" + replacement
        return text[:insertion_point] + replacement + "\n" + text[insertion_point:]

    return text[:match.start()] + replacement + text[match.end():]


def upsert_value(text, section_name, key, value):
    if isinstance(value, list):
        span = find_toplevel_section_span(text, section_name)
        if span is None:
            addition = f"\n[{section_name}]\n{key} = {serialize_array(value)}\n"
            return text.rstrip("\n") + "\n" + addition

        body_start, body_end = span
        array_span = find_array_span(text, body_start, body_end, key)
        replacement = f"{key} = {serialize_array(value)}"
        if array_span is None:
            insertion_point = body_end
            prefix = text[:insertion_point]
            if not prefix.endswith("\n"):
                replacement = "\n" + replacement
            return text[:insertion_point] + replacement + "\n" + text[insertion_point:]

        key_start, array_end = array_span
        return text[:key_start] + replacement + text[array_end:]

    return upsert_scalar(text, section_name, key, value)


if not config_file.exists():
    lines = [
        "[allow]",
        f"read = {serialize_array(fresh_read)}",
        f"write = {serialize_array(fresh_write)}",
        f"ports = {serialize_array(ports)}",
        "",
        "[sandbox]",
        f'agent = {json.dumps(agent)}',
        "validate = false",
        "yes = true",
        "allow_gpg_signing = true",
        "allow_env_files = false",
        "allow_localhost_any = true",
        "quiet = true",
        "deny_clipboard = false",
        "allow_jvm_attach = true",
        "gradle_init = true",
        "allow_docker = true",
        f"allow_cache_exec = {serialize_array(fresh_cache_exec)}",
        "",
    ]
    config_file.parent.mkdir(parents=True, exist_ok=True)
    config_file.write_text("\n".join(lines), encoding="utf-8")
    print("CREATED")
    sys.exit(0)

raw = config_file.read_text(encoding="utf-8")
try:
    data = tomllib.loads(raw)
except tomllib.TOMLDecodeError as exc:
    print(f"PARSE_ERROR {exc}")
    sys.exit(4)

allow = data.get("allow", {})
sandbox = data.get("sandbox", {})

existing_read = list(allow.get("read", []))
existing_write = list(allow.get("write", []))
existing_ports = list(allow.get("ports", []))
# Ved oppdatering legges ingenting til i read. Bredere tilganger listet i
# LEGACY_READ_REMOVE fjernes.
new_read = [p for p in existing_read if p not in LEGACY_READ_REMOVE]
new_write = [p for p in existing_write if p not in LEGACY_WRITE_REMOVE]
new_ports = list(existing_ports)

for value in required_write:
    if value not in new_write:
        new_write.append(value)
for value in required_ports:
    if value not in new_ports:
        new_ports.append(value)

# Avvik fra Watson: ingen localhost-liste. allow_localhost_any dekker lokal trafikk.
desired_allow = {}
desired_sandbox = {
    "agent": agent,
    "validate": False,
    # Avvik fra Watson: .env-filer kan inneholde secrets. Watson tillater dem.
    "allow_env_files": False,
    "allow_localhost_any": True,
    "allow_gpg_signing": True,
    "quiet": True,
    "yes": True,
    "deny_clipboard": False,
    "allow_jvm_attach": True,
    "gradle_init": True,
    "allow_docker": True,
    "allow_cache_exec": ["ms-playwright"],
}
# Avvik fra Watson: Watson slår av proxy, gh_guard og git_guard. Vi lar
# brukerens eller cplt sine standardverdier stå.
desired_guards = {}
desired_proxy = {}

needs_update = (
    new_read != existing_read
    or new_write != existing_write
    or new_ports != existing_ports
    or any(allow.get(key) != value for key, value in desired_allow.items())
    or any(sandbox.get(key) != value for key, value in desired_sandbox.items())
    or any(data.get("proxy", {}).get(key) != value for key, value in desired_proxy.items())
    or any(
        data.get(section_name, {}).get(key) != value
        for section_name, values in desired_guards.items()
        for key, value in values.items()
    )
)

if not needs_update:
    print("ALREADY_OK")
    sys.exit(0)

updated_text = raw
if new_read != existing_read:
    updated_text = upsert_array(updated_text, "allow", "read", new_read)
if new_write != existing_write:
    updated_text = upsert_array(updated_text, "allow", "write", new_write)
if new_ports != existing_ports:
    updated_text = upsert_array(updated_text, "allow", "ports", new_ports)

for key, value in desired_allow.items():
    updated_text = upsert_value(updated_text, "allow", key, value)
for key, value in desired_sandbox.items():
    updated_text = upsert_value(updated_text, "sandbox", key, value)
for key, value in desired_proxy.items():
    updated_text = upsert_value(updated_text, "proxy", key, value)
for section_name, values in desired_guards.items():
    for key, value in values.items():
        updated_text = upsert_value(updated_text, section_name, key, value)

# Sikkerhetssjekk: den patchede teksten skal fortsatt være gyldig TOML med
# nøyaktig de verdiene vi tilsiktet, før vi skriver den til disk.
try:
    verify_data = tomllib.loads(updated_text)
except tomllib.TOMLDecodeError as exc:
    print(f"PATCH_VERIFICATION_FAILED {exc}")
    sys.exit(6)

verify_read = verify_data.get("allow", {}).get("read", [])
verify_write = verify_data.get("allow", {}).get("write", [])
verify_ports = verify_data.get("allow", {}).get("ports", [])
if verify_read != new_read or verify_write != new_write or verify_ports != new_ports:
    print("PATCH_VERIFICATION_FAILED unexpected allow contents after patch")
    sys.exit(6)
for key, value in desired_allow.items():
    if verify_data.get("allow", {}).get(key) != value:
        print(f"PATCH_VERIFICATION_FAILED unexpected allow.{key} after patch")
        sys.exit(6)
for key, value in desired_sandbox.items():
    if verify_data.get("sandbox", {}).get(key) != value:
        print(f"PATCH_VERIFICATION_FAILED unexpected sandbox.{key} after patch")
        sys.exit(6)
for key, value in desired_proxy.items():
    if verify_data.get("proxy", {}).get(key) != value:
        print(f"PATCH_VERIFICATION_FAILED unexpected proxy.{key} after patch")
        sys.exit(6)
for section_name, values in desired_guards.items():
    for key, value in values.items():
        if verify_data.get(section_name, {}).get(key) != value:
            print(f"PATCH_VERIFICATION_FAILED unexpected {section_name}.{key} after patch")
            sys.exit(6)

timestamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
backup_file = config_file.with_name(f"{config_file.name}.bak.{timestamp}")
backup_file.write_text(raw, encoding="utf-8")
config_file.write_text(updated_text, encoding="utf-8")
print(f"UPDATED {backup_file}")
