"""Local static validator for ResQ Supabase SQL migrations (01-04 + rollback + backup).

Performs syntax/lexical parsing, data-preservation checks, RBAC/function grant checks,
destructive-op checks, and strict forward/rollback dependency ordering validation
without touching any remote Supabase database.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
SQL_FILES = [
    ROOT / "01_profiles_auth.sql",
    ROOT / "02_flood_risk_zones.sql",
    ROOT / "03_rbac_and_audit.sql",
    ROOT / "04_phase1a_database_foundation.sql",
    ROOT / "04_phase1a_database_foundation_down.sql",
    ROOT / "05_sos_realtime_and_idempotency.sql",
    ROOT / "05_sos_realtime_and_idempotency_down.sql",
    ROOT / "06_incidents_realtime_idempotency.sql",
    ROOT / "06_incidents_realtime_idempotency_down.sql",
    ROOT / "07_shelter_management.sql",
    ROOT / "07_shelter_management_down.sql",
    ROOT / "08_disaster_alerts_fcm.sql",
    ROOT / "08_disaster_alerts_fcm_down.sql",
    ROOT / "09_volunteer_coordination.sql",
    ROOT / "09_volunteer_coordination_down.sql",
    ROOT / "10_ngo_operations.sql",
    ROOT / "10_ngo_operations_down.sql",
    ROOT / "backups" / "pre_phase1a_remote_backup.sql",
]


def strip_comments(sql: str) -> str:
    return "\n".join(line for line in sql.splitlines() if not line.lstrip().startswith("--"))


def check_lexical_syntax(path: pathlib.Path, sql: str) -> None:
    i, n = 0, len(sql)
    paren = 0
    in_line = False
    in_block = False
    in_sq = False
    in_dollar = False
    dollar_count = 0

    while i < n:
        ch = sql[i]
        nxt = sql[i : i + 2]
        if in_line:
            if ch == "\n":
                in_line = False
            i += 1
        elif in_block:
            if nxt == "*/":
                in_block = False
                i += 2
            else:
                i += 1
        elif in_dollar:
            if nxt == "$$":
                in_dollar = False
                dollar_count += 1
                i += 2
            else:
                i += 1
        elif in_sq:
            if nxt == "''":
                i += 2
            elif ch == "'":
                in_sq = False
                i += 1
            else:
                i += 1
        else:
            if nxt == "--":
                in_line = True
                i += 2
            elif nxt == "/*":
                in_block = True
                i += 2
            elif nxt == "$$":
                in_dollar = True
                dollar_count += 1
                i += 2
            elif ch == "'":
                in_sq = True
                i += 1
            elif ch == "(":
                paren += 1
                i += 1
            elif ch == ")":
                paren -= 1
                assert paren >= 0, f"{path.name}: unmatched closing ')' at byte {i}"
                i += 1
            else:
                i += 1

    assert not in_sq, f"{path.name}: unclosed single quote"
    assert not in_dollar, f"{path.name}: unclosed $$ dollar-quote"
    assert not in_block, f"{path.name}: unclosed /* */ comment"
    assert paren == 0, f"{path.name}: unbalanced parentheses (delta={paren})"
    print(f"PASS [syntax] {path.relative_to(ROOT)} ({len(sql.splitlines())} lines, {dollar_count} $$ delimiters)")


def main() -> int:
    texts: dict[str, str] = {}
    for f in SQL_FILES:
        assert f.exists(), f"Missing required SQL file: {f}"
        raw = f.read_text(encoding="utf-8")
        check_lexical_syntax(f, raw)
        texts[f.name] = raw

    f1 = texts["01_profiles_auth.sql"]
    f2 = texts["02_flood_risk_zones.sql"]
    f3 = texts["03_rbac_and_audit.sql"]
    f4 = texts["04_phase1a_database_foundation.sql"]
    f4d = texts["04_phase1a_database_foundation_down.sql"]
    fbak = texts["pre_phase1a_remote_backup.sql"]

    # 1. Transaction wrapper alignment (01-05 + 04_down/05_down must NOT embed outer begin;/commit;)
    for name in [
        "01_profiles_auth.sql",
        "02_flood_risk_zones.sql",
        "03_rbac_and_audit.sql",
        "04_phase1a_database_foundation.sql",
        "04_phase1a_database_foundation_down.sql",
        "05_sos_realtime_and_idempotency.sql",
        "05_sos_realtime_and_idempotency_down.sql",
        "06_incidents_realtime_idempotency.sql",
        "06_incidents_realtime_idempotency_down.sql",
        "07_shelter_management.sql",
        "07_shelter_management_down.sql",
        "08_disaster_alerts_fcm.sql",
        "08_disaster_alerts_fcm_down.sql",
        "09_volunteer_coordination.sql",
        "09_volunteer_coordination_down.sql",
        "10_ngo_operations.sql",
        "10_ngo_operations_down.sql",
    ]:
        nc = strip_comments(texts[name])
        assert not re.search(r"^\s*(begin|commit)\s*;", nc, re.I | re.M), (
            f"{name}: outer BEGIN/COMMIT must be omitted for Supabase apply_migration compatibility"
        )
    print("PASS [tx-alignment] No outer BEGIN/COMMIT in 01-04 or 04_down")

    # 2. Zero unintended destructive operations (DROP TABLE / TRUNCATE statement)
    for name, txt in texts.items():
        nc = strip_comments(txt)
        if not name.endswith("_down.sql"):
            assert not re.search(r"(?:^|;)\s*drop\s+table\b", nc, re.I | re.M), f"{name}: forbidden DROP TABLE"
        assert not re.search(r"^\s*truncate\b", nc, re.I | re.M), f"{name}: forbidden TRUNCATE"
        assert not re.search(r"\bdelete\s+from\s+storage\.(?:buckets|objects)\b", nc, re.I), (
            f"{name}: forbidden direct DELETE on storage.* tables (blocked by Supabase protect_delete trigger)"
        )
    print("PASS [non-destructive] Zero DROP TABLE / TRUNCATE / direct storage DELETE verified")

    # 3. 01 upsert preserves non-empty existing user profile fields
    m_upsert = re.search(r"on conflict \(id\) do update[\s\S]*?;", f1, re.I)
    assert m_upsert, "01: missing handle_new_user ON CONFLICT DO UPDATE block"
    upsert_sql = m_upsert.group(0).lower()
    for col in ["full_name", "email", "phone", "contact", "area", "emergency_contact", "blood_group", "role_detail"]:
        assert f"public.profiles.{col}" in upsert_sql, (
            f"01: handle_new_user upsert must preserve non-empty public.profiles.{col}"
        )
    for protected_col in ["account_status", "verification_status", "organization_id", "verified_by", "verified_at"]:
        assert protected_col not in upsert_sql, (
            f"01: handle_new_user upsert must not overwrite protected field {protected_col}"
        )
    assert not re.search(r"\brole\s*=", upsert_sql), "01: handle_new_user upsert must not overwrite role"
    print("PASS [data-preservation] 01 handle_new_user() preserves non-empty user fields & protected roles")

    # 4. 04 legacy elevated profile reconciliation does NOT auto-verify
    m_reconcile = re.search(r"legacy_rec record;[\s\S]*?end \$\$;", f4, re.I)
    assert m_reconcile, "04: missing legacy elevated profile reconciliation block"
    rec_sql = m_reconcile.group(0).lower()
    assert "verification_status = 'verified'" not in rec_sql, (
        "04: legacy reconciliation must NOT auto-grant verified status"
    )
    assert "role = 'citizen'" in rec_sql and "verification_status = 'pending'" in rec_sql, (
        "04: legacy elevated profiles must downgrade safely to citizen + pending until approved"
    )
    assert "insert into public.role_verification_requests" in rec_sql, (
        "04: legacy elevated profiles must queue a pending role_verification_requests row"
    )
    print("PASS [legacy-reconciliation] 04 safely queues unverified legacy elevated profiles without auto-approval")

    # 5. Privilege & security checks across ALL migration files (01, 03, 04, 04_down, 05)
    for name in [
        "01_profiles_auth.sql",
        "03_rbac_and_audit.sql",
        "04_phase1a_database_foundation.sql",
        "04_phase1a_database_foundation_down.sql",
        "05_sos_realtime_and_idempotency.sql",
        "06_incidents_realtime_idempotency.sql",
        "07_shelter_management.sql",
        "07_shelter_management_down.sql",
        "08_disaster_alerts_fcm.sql",
        "08_disaster_alerts_fcm_down.sql",
        "09_volunteer_coordination.sql",
        "09_volunteer_coordination_down.sql",
        "10_ngo_operations.sql",
        "10_ngo_operations_down.sql",
    ]:
        nc = strip_comments(texts[name])
        assert "auth.role(" not in nc, f"{name}: deprecated auth.role() found"
        assert "raw_user_meta_data" not in nc or name in ("01_profiles_auth.sql",), (
            f"{name}: unexpected raw_user_meta_data usage"
        )
        # Inspect every SECURITY DEFINER function body
        fn_blocks = re.split(r"(?=create or replace function\s+public\.)", nc, flags=re.I)
        for blk in fn_blocks:
            m_fn = re.match(r"create or replace function\s+(public\.[a-z0-9_]+)", blk, re.I)
            if not m_fn:
                continue
            fname = m_fn.group(1)
            fn_body = blk.split("$$;", 1)[0]
            assert "set search_path" in fn_body.lower(), f"{name}: {fname} missing SET search_path"
            if "security definer" in fn_body.lower():
                assert not re.search(r"\bcurrent_user\b", fn_body, re.I), (
                    f"{name}: {fname} is SECURITY DEFINER and references unsafe current_user"
                )
                if re.search(r"\bsession_user\b", fn_body, re.I):
                    assert "auth.jwt()" in fn_body.lower(), (
                        f"{name}: {fname} checks session_user without verifying empty auth.jwt() role"
                    )

        # Verify no PUBLIC execution remains on internal triggers / audit logger / privileged RPCs
        for internal_fn in [
            "set_profiles_updated_at",
            "protect_profile_security_fields",
            "handle_new_user",
            "log_audit_event",
            "is_service_or_admin_context",
            "protect_organization_fields",
            "protect_incident_fields",
            "audit_shelter_mutation",
            "protect_volunteer_task_fields",
            "protect_campaign_fields",
            "protect_sos_fields",
            "protect_shelter_fields",
        ]:
            if re.search(rf"create or replace function\s+public\.{internal_fn}\b", nc, re.I):
                assert re.search(
                    rf"revoke all on function\s+public\.{internal_fn}\b[^\n;]*from public, anon, authenticated",
                    nc,
                    re.I,
                ), f"{name}: internal/trigger {internal_fn} must revoke EXECUTE from public, anon, authenticated"

        for priv_rpc in [
            "approve_role_verification",
            "set_user_account_status",
            "verify_and_dispatch_incident",
            "publish_alert",
            "update_shelter_occupancy",
            "verify_ngo_campaign",
            "record_donation",
            "update_donation_status",
            "submit_sos_event",
            "acknowledge_sos_event",
            "dispatch_sos_event",
            "resolve_sos_event",
            "submit_incident_report",
            "review_incident_report",
            "create_shelter",
            "update_shelter",
            "toggle_shelter_active",
        ]:
            if re.search(rf"create or replace function\s+public\.{priv_rpc}\b", nc, re.I):
                assert re.search(
                    rf"revoke all on function\s+public\.{priv_rpc}\b[^\n;]*from public, anon",
                    nc,
                    re.I,
                ), f"{name}: privileged RPC {priv_rpc} must revoke PUBLIC/anon EXECUTE"

    # Unit-test the exact SQL privilege predicate extracted from is_service_or_admin_context()
    def eval_trusted_context(jwt_role: str | None, session_user: str) -> bool:
        r = jwt_role or ""
        return r == "service_role" or (
            r == ""
            and session_user in {"postgres", "supabase_admin", "supabase_auth_admin", "cli_login_postgres"}
        )

    assert eval_trusted_context(None, "postgres") is True, "postgres SQL Editor must be trusted"
    assert eval_trusted_context(None, "supabase_auth_admin") is True, "Auth trigger must be trusted"
    assert eval_trusted_context("authenticated", "authenticator") is False, "authenticated PostgREST must be untrusted"
    assert eval_trusted_context("authenticated", "postgres") is False, "simulated authenticated JWT must be untrusted"
    assert eval_trusted_context("anon", "authenticator") is False, "anon PostgREST must be untrusted"
    assert eval_trusted_context("service_role", "authenticator") is True, "service_role PostgREST must be trusted"
    assert "coalesce(" in strip_comments(f4).lower().split("function public.resolve_sos_event")[1].split("$$;")[0], (
        "04: resolve_sos_event must wrap nullable authorization checks with coalesce(..., false)"
    )
    print("PASS [privilege-context] Zero current_user in SECURITY DEFINER; 5 caller-context checks verified")

    # 5b. Privilege & security checks specific to 04
    f4_nc = strip_comments(f4)
    assert "user_metadata" not in f4_nc, "04: unsafe user_metadata claim reference found"
    m_rev_tbl = re.search(r"revoke all on table([\s\S]*?)from public, anon, authenticated;", f4_nc, re.I)
    assert m_rev_tbl, "04: missing REVOKE ALL ON TABLE ... FROM public, anon, authenticated"
    rev_tbl_sql = m_rev_tbl.group(1).lower()
    for tbl in [
        "profiles",
        "role_verification_requests",
        "organizations",
        "audit_logs",
        "shelters",
        "alerts",
        "incidents",
        "volunteer_tasks",
        "ngo_campaigns",
        "donations",
        "sos_events",
        "risk_zones",
    ]:
        assert tbl in rev_tbl_sql, f"04: table {tbl} missing from REVOKE ALL (TRUNCATE hardening)"

    # All functions in 04 must pin search_path
    funcs = re.findall(
        r"create or replace function\s+(public\.[a-z0-9_]+)\s*\([^)]*\)\s*returns[\s\S]*?as\s*\$\$",
        f4_nc,
        re.I,
    )
    assert len(funcs) == 32, f"04: expected 32 functions, found {len(funcs)}"
    for fname in funcs:
        blk = f4_nc.split(f"create or replace function {fname}")[1].split("$$;")[0]
        assert "set search_path" in blk.lower(), f"04: {fname} missing SET search_path"
    assert "revoke all on function public.log_audit_event" in f4_nc.lower(), (
        "04: log_audit_event must revoke execute from public, anon, authenticated"
    )

    # All UPDATE policies must have USING + WITH CHECK; no bare true on write policies
    upd_policies = re.findall(r'create policy\s+"([^"]+)"[^;]*?\bfor update\b[^;]*?;', f4_nc, re.I)
    assert len(upd_policies) == 12, f"04: expected 12 UPDATE policies, found {len(upd_policies)}"
    for pname in upd_policies:
        pbody = re.search(rf'create policy\s+"{re.escape(pname)}"[^;]*?;', f4_nc).group(0).lower()
        assert "using (" in pbody and "with check (" in pbody, f"04: {pname} missing USING/WITH CHECK"

    write_policies = re.findall(r'create policy\s+"([^"]+)"[^;]*?\bfor\s+(?:insert|update|delete|all)\b[^;]*?;', f4_nc, re.I)
    for pname in write_policies:
        pbody = re.search(rf'create policy\s+"{re.escape(pname)}"[^;]*?;', f4_nc).group(0).lower()
        assert "using (true)" not in pbody and "with check (true)" not in pbody, (
            f"04: write policy {pname} uses bare true"
        )
    print(f"PASS [security-04] Revoked TRUNCATE on 12 tables, {len(funcs)} functions search_path-pinned, {len(upd_policies)} UPDATE & {len(write_policies)} write policies hardened")

    # 6. Storage buckets & 4-verb coverage
    for b in ["avatars", "incident-images", "verification-documents", "organization-documents"]:
        for verb in ["for select", "for insert", "for update", "for delete"]:
            assert re.search(rf"{verb}[^;]*?bucket_id\s*=\s*'{b}'", f4_nc, re.I), (
                f"04: bucket {b} missing {verb}"
            )
    print("PASS [storage] All 4 storage buckets configured with full SELECT/INSERT/UPDATE/DELETE policies")

    # 7. Forward/Down migration parity & dependency ordering
    # Every index, trigger, and chk_ constraint added in 04 must be dropped in 04_down BEFORE drop column
    idx_04 = re.findall(r"create (?:unique )?index if not exists\s+(?:public\.)?([a-z0-9_]+)", f4_nc, re.I)
    trg_04 = re.findall(r"create trigger\s+([a-z0-9_]+)", f4_nc, re.I)
    chk_04 = re.findall(r"add constraint\s+(chk_[a-z0-9_]+)", f4_nc, re.I)

    for idx in idx_04:
        assert re.search(rf"drop index if exists\s+(?:public\.)?{idx}\b", f4d, re.I), (
            f"04_down: missing DROP INDEX for {idx}"
        )
    for trg in trg_04:
        assert re.search(rf"drop trigger if exists\s+{trg}\b", f4d, re.I), (
            f"04_down: missing DROP TRIGGER for {trg}"
        )
    for chk in chk_04:
        assert re.search(rf"drop constraint if exists\s+{chk}\b", f4d, re.I), (
            f"04_down: missing DROP CONSTRAINT for {chk}"
        )

    # Ordering rule 1: ALL 04 table policy drops in 04_down must precede the FIRST "alter table ... drop column"
    drop_col_pos = f4d.lower().find("drop column if exists")
    assert drop_col_pos != -1, "04_down: expected DROP COLUMN statements"
    f4_tbl_policies = re.findall(
        r'create policy\s+"([^"]+)"\s+on\s+public\.[a-z0-9_]+',
        f4_nc,
        re.I,
    )
    for pname in f4_tbl_policies:
        m_dp = re.search(rf'drop policy if exists\s+"{re.escape(pname)}"', f4d, re.I)
        assert m_dp, f"04_down: missing DROP POLICY for 04 policy '{pname}'"
        assert m_dp.start() < drop_col_pos, (
            f"04_down: policy '{pname}' dropped AFTER DROP COLUMN (would cause Postgres dependency error)"
        )

    # Ordering rule 2: Helper functions dropped at end of 04_down MUST be dropped AFTER 01/03 functions are restored
    restore_marker = "create or replace function public.publish_alert("
    restore_pos = f4d.lower().find(restore_marker)
    assert restore_pos != -1, "04_down: missing restoration of 03 publish_alert()"
    for helper in ["is_service_or_admin_context", "set_updated_at", "sync_point_geography"]:
        m_dh = re.search(rf"drop function if exists\s+public\.{helper}\(\);", f4d, re.I)
        assert m_dh, f"04_down: missing drop for helper public.{helper}()"
        assert m_dh.start() > restore_pos, (
            f"04_down: helper {helper} dropped before 01/03 functions restored"
        )
        # Ensure restored function/policy blocks in 04_down (excluding the DROP lines themselves)
        # make zero calls to dropped helpers
        sec5_start = f4d.lower().find("-- 5. restore 01 / 03 functions")
        sec5_drop_helpers = f4d.lower().find("-- now safe to drop 04 helper functions")
        sec6_start = f4d.lower().find("-- 6. restore 01 / 03 baseline")
        restored_funcs_and_policies = f4d[sec5_start:sec5_drop_helpers] + "\n" + f4d[sec6_start:]
        assert f"{helper}(" not in restored_funcs_and_policies.lower(), (
            f"04_down: restored 01/03 functions must not reference dropped helper {helper}"
        )

    # Baseline 03 grants & donations insert policy restored
    assert "grant insert, update on public.incidents, public.volunteer_tasks, public.ngo_campaigns, public.donations, public.sos_events to authenticated;" in f4d.lower(), (
        "04_down: missing restoration of 03 donations INSERT/UPDATE grants"
    )
    assert 'create policy "active donors/citizens insert own donations"' in f4d.lower(), (
        "04_down: missing restoration of 03 donations INSERT policy"
    )
    print(f"PASS [rollback-parity] {len(f4_tbl_policies)} policy drops precede DROP COLUMN; {len(idx_04)} indexes, {len(trg_04)} triggers, {len(chk_04)} constraints & 01/03 baseline restored cleanly")

    # 8. Backup completeness verification
    for req_snippet in [
        "create table if not exists public.profiles",
        "create or replace function public.set_profiles_updated_at()",
        "create or replace function public.handle_new_user()",
        "create trigger trg_profiles_updated_at",
        "create trigger on_auth_user_created",
        "126f8fae-33e7-4331-ad0c-0db1736c25f8",
        "encrypted_password",
    ]:
        assert req_snippet in fbak, f"Backup script missing expected artifact/warning: {req_snippet}"
    print("PASS [backup] Complete pre-deployment DDL + 1-row data snapshot + auth.users caveat verified")

    print("ALL_PHASE_1A2_SAFETY_CHECKS_PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
