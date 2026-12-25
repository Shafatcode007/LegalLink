#!/usr/bin/env python3
"""Metadata-only seed generator for the PR #83 legal acts catalog.

Reads the curated allowlist (scripts/curated_acts_allowlist.json) and
validates every entry against the local Kaggle extraction
(filtered_act_list.csv + acts/act-print-<id>.json), then emits
deterministic SQL:

  * a generated marker block inside db/seed.sql AND supabase/seed.sql
    (byte-identical pair; auto-applied by every local reset/CI flow),
  * mirrored standalone copies db/seeds/legal_acts_seed.sql and
    supabase/seeds/legal_acts_seed.sql (byte-identical pair).

LICENSING GUARD (PR #83): metadata ONLY — titles, years, languages,
source URLs, attribution, review flags, curation notes. Statutory body
text (sections[].section_content) is NEVER read or emitted here. The
source dataset ships no open-license file; --include-bodies fails fast
without --confirm-license-verified and remains unimplemented pending
legal sign-off.

Never prints or stores secrets. Deterministic: no timestamps in output.
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import sys
import unicodedata
from pathlib import Path

ALLOWLIST_VERSION = 1
DATASET_FETCHED_AT = "2025-07-19T00:00:00+00"
MARKER_START = (
    "-- >>> GENERATED BLOCK: legal_acts_seed v1 START "
    "(scripts/seed_legal_acts.py — regenerate, never hand-edit) <<<"
)
MARKER_END = "-- >>> GENERATED BLOCK: legal_acts_seed v1 END <<<"
BN_DIGITS = "০১২৩৪৫৬৭৮৯"
CASE_TYPES = ("bail", "criminal", "family", "property", "labor", "women_child")
LANG_FROM_JSON = {"english": "en", "bengali": "bn"}


def translate_bangla_digits(raw: str) -> str:
    out = []
    for ch in raw.strip():
        idx = BN_DIGITS.find(ch)
        out.append(chr(48 + idx) if idx >= 0 else ch)
    return "".join(out).strip()


def sanitize_title(title: str) -> str:
    """Strip repeal suffixes, [***] masking tokens and footnote bleed."""
    cleaned = re.sub(r"\s*\[Repealed\]\s*$", "", title, flags=re.IGNORECASE)
    cleaned = cleaned.replace("[***]", "")
    cleaned = re.sub(r"^([A-Za-z ]+)\d+\[\1?\]?", lambda m: m.group(1), cleaned)
    cleaned = re.sub(r"\s{2,}", " ", cleaned).strip()
    return unicodedata.normalize("NFC", cleaned)


def sql_str(value: str | None) -> str:
    if value is None or value == "":
        return "NULL"
    return "'" + value.replace("'", "''") + "'"


def load_csv_index(csv_path: Path) -> dict[int, dict]:
    index: dict[int, dict] = {}
    with csv_path.open(encoding="utf-8-sig", newline="") as handle:
        for row in csv.DictReader(handle):
            match = re.search(r"act-print-(\d+)", row.get("full_text") or "")
            if not match:
                match = re.search(r"act-print-(\d+)", row.get("Act Link") or "")
            if match:
                index[int(match.group(1))] = row
    return index


def read_language(act_json: Path) -> str | None:
    try:
        data = json.loads(act_json.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    lang = data.get("language")
    return LANG_FROM_JSON.get(lang) if isinstance(lang, str) else None


def infer_language(title: str) -> str:
    return "bn" if re.search(r"[\u0980-\u09ff]", title) else "en"


def build_rows(allowlist: dict, csv_index: dict, acts_dir: Path):
    act_rows: list[str] = []
    mapping_rows: list[str] = []
    report: dict[str, list] = {"validated": [], "skipped": [], "warnings": []}

    for aid_str in sorted(allowlist["acts"], key=int):
        aid = int(aid_str)
        act = allowlist["acts"][aid_str]
        row = csv_index.get(aid)
        act_file = acts_dir / f"act-print-{aid}.json"
        if row is None:
            report["skipped"].append(f"{aid}: no CSV row")
            continue
        if str(row.get("is_repealed", "")).strip().lower() == "true":
            report["skipped"].append(f"{aid}: marked repealed in CSV")
            continue
        if not act_file.exists():
            report["skipped"].append(f"{aid}: act JSON file missing")
            continue

        title = act["title_display"]
        year = act.get("display_year")
        if year is None:
            year = int(translate_bangla_digits(row["Act Year"]))
        elif year != int(translate_bangla_digits(row["Act Year"])):
            report["warnings"].append(
                f"{aid}: display_year {year} overrides CSV year "
                f"{translate_bangla_digits(row['Act Year'])}"
            )
        csv_title = sanitize_title(row["Act Title"])
        if csv_title != title:
            report["warnings"].append(
                f"{aid}: allowlist title differs from sanitized CSV title"
            )
        language = act.get("language_override") or read_language(act_file)
        if language is None:
            language = infer_language(title)
        elif read_language(act_file) not in (None, language):
            report["warnings"].append(
                f"{aid}: language_override overrides dataset field"
            )
        url = f"https://bdlaws.minlaw.gov.bd/act-print-{aid}.html"
        csv_link = (row.get("Act Link") or "").replace("http://", "https://")
        if csv_link.rstrip("/") != url and "act-print-" in csv_link:
            report["warnings"].append(f"{aid}: canonical URL differs from CSV link")

        act_rows.append(
            "  ("
            f"{aid}, {sql_str(title)}, {sql_str(act.get('title_bn_secondary'))}, "
            f"{year}, {sql_str(language)}, true, "
            f"{'true' if act.get('needs_2026_review') else 'false'}, "
            f"{sql_str(act.get('amendment_note_en'))}, "
            f"{sql_str(act.get('amendment_note_bn'))}, {sql_str(url)}, "
            f"{sql_str(DATASET_FETCHED_AT)})"
        )
        mappings = act.get("mappings") or {}
        for ctype in CASE_TYPES:
            entry = mappings.get(ctype)
            if entry is None:
                continue
            mapping_rows.append(
                "  ("
                f"{sql_str(ctype)}, {aid}, {entry['rank']}, "
                f"{sql_str(entry.get('note_en'))}, {sql_str(entry.get('note_bn'))})"
            )
        report["validated"].append(aid)

    return act_rows, mapping_rows, report


def render_block(act_rows: list[str], mapping_rows: list[str]) -> str:
    lines = [
        MARKER_START,
        "-- Legal acts catalog (metadata only — licensing guard: zero body text).",
        f"-- Acts: {len(act_rows)} | case_type mappings: {len(mapping_rows)}",
        "insert into public.legal_acts",
        "  (id, title, title_bn, year, language, is_active, needs_2026_review,",
        "   amendment_note_en, amendment_note_bn, source_url, fetched_at)",
        "values",
        ",\n".join(act_rows),
        "on conflict (id) do nothing;",
        "",
        "insert into public.case_type_statutes",
        "  (case_type, act_id, relevance_rank, note_en, note_bn)",
        "values",
        ",\n".join(mapping_rows),
        "on conflict (case_type, act_id) do nothing;",
        MARKER_END,
    ]
    return "\n".join(lines) + "\n"


def render_standalone(block: str) -> str:
    header = (
        "-- db/seeds/legal_acts_seed.sql\n"
        "-- Metadata-only seed fragment (mirrored byte-identically in\n"
        "-- supabase/seeds/). Generated by scripts/seed_legal_acts.py from\n"
        "-- scripts/curated_acts_allowlist.json v1 + the local Kaggle\n"
        "-- extraction. NO statutory body text (licensing guard).\n"
        "-- Already applied automatically via the generated block inside\n"
        "-- db/seed.sql / supabase/seed.sql; this copy exists for manual\n"
        "-- review and targeted re-application.\n"
    )
    return header + "begin;\n\n" + block + "\ncommit;\n"


def splice_markers(seed_path: Path, block: str) -> None:
    text = seed_path.read_text(encoding="utf-8")
    start = text.find(MARKER_START)
    end = text.find(MARKER_END)
    if start == -1 or end == -1:
        commit_idx = text.rfind("\ncommit;")
        if commit_idx == -1:
            raise SystemExit(f"{seed_path}: no commit; anchor found")
        insert_at = commit_idx
        new_text = text[:insert_at] + "\n" + block + text[insert_at:]
    else:
        end_line_end = text.find("\n", end) + 1
        new_text = text[:start] + block + text[end_line_end:]
    seed_path.write_text(new_text, encoding="utf-8")


def assert_no_body_text(blobs: list[str]) -> None:
    forbidden = ("section_content", "footnote_text", "token_count")
    for blob in blobs:
        for token in forbidden:
            if token in blob:
                raise SystemExit(f"LICENSE GUARD VIOLATION: '{token}' in output")


def assert_pairs_identical(left: Path, right: Path) -> None:
    if left.read_bytes() != right.read_bytes():
        raise SystemExit(f"MIRROR MISMATCH: {left} != {right}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset-dir", default=r"D:\LegalLink\Dataset\archive(1)")
    parser.add_argument("--repo-root", default=".")
    parser.add_argument(
        "--allowlist", default=str(Path("scripts") / "curated_acts_allowlist.json")
    )
    parser.add_argument("--mode", choices=("metadata", "bodies"), default="metadata")
    parser.add_argument("--include-bodies", action="store_true")
    parser.add_argument("--confirm-license-verified", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    if args.include_bodies and not args.confirm_license_verified:
        parser.error(
            "--include-bodies requires --confirm-license-verified "
            "(the archive has no open-license file; see allowlist.license_note)"
        )
    if args.mode == "bodies" or args.include_bodies:
        print(
            "BODY EMISSION IS DELIBERATELY DISABLED IN PR #83 pending written "
            "license verification. Confirm flag acknowledged, but metadata-only "
            "mode is the only implemented path.",
            file=sys.stderr,
        )
        return 2

    repo = Path(args.repo_root).resolve()
    dataset = Path(args.dataset_dir)
    allowlist_path = Path(args.allowlist)
    if not allowlist_path.is_absolute():
        allowlist_path = repo / allowlist_path

    allowlist = json.loads(allowlist_path.read_text(encoding="utf-8"))
    if allowlist.get("version") != ALLOWLIST_VERSION:
        raise SystemExit("allowlist version mismatch")

    csv_index = load_csv_index(dataset / "filtered_act_list.csv")
    acts_dir = dataset / "acts"
    act_rows, mapping_rows, report = build_rows(allowlist, csv_index, acts_dir)

    per_type = {t: sum(1 for r in mapping_rows if f"'{t}'" in r.split(",")[0]) for t in CASE_TYPES}
    flagged = [
        a
        for a in report["validated"]
        if allowlist["acts"][str(a)].get("needs_2026_review")
    ]

    print(f"allowlist acts       : {len(allowlist['acts'])}")
    print(f"validated for seeding: {len(report['validated'])}")
    print(f"skipped              : {len(report['skipped'])}")
    for item in report["skipped"]:
        print(f"  SKIP {item}")
    print(f"warnings             : {len(report['warnings'])}")
    for item in report["warnings"]:
        print(f"  WARN {item}")
    print(f"mappings emitted     : {len(mapping_rows)}  per type: {per_type}")
    print(f"needs_2026_review    : {sorted(flagged, key=int)}")

    if args.dry_run:
        print("DRY RUN: nothing written.")
        return 0

    block = render_block(act_rows, mapping_rows)
    standalone = render_standalone(block)
    assert_no_body_text([block, standalone])

    db_seed = repo / "db" / "seed.sql"
    supa_seed = repo / "supabase" / "seed.sql"
    splice_markers(db_seed, block)
    splice_markers(supa_seed, block)
    db_standalone = repo / "db" / "seeds" / "legal_acts_seed.sql"
    supa_standalone = repo / "supabase" / "seeds" / "legal_acts_seed.sql"
    db_standalone.parent.mkdir(parents=True, exist_ok=True)
    supa_standalone.parent.mkdir(parents=True, exist_ok=True)
    db_standalone.write_text(standalone, encoding="utf-8")
    supa_standalone.write_text(standalone, encoding="utf-8")

    assert_pairs_identical(db_seed, supa_seed)
    assert_pairs_identical(db_standalone, supa_standalone)
    assert_no_body_text(
        [db_seed.read_text(encoding="utf-8"), db_standalone.read_text(encoding="utf-8")]
    )

    print(
        f"wrote: {db_seed} + {supa_seed} (marker block, byte-identical)\n"
        f"       {db_standalone} + {supa_standalone} (standalone, byte-identical)"
    )
    print(f"emitted bytes: block={len(block.encode('utf-8'))}")
    return 0


if __name__ == "__main__":
    sys.exit(main())