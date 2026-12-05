# Silverfire v0.4.0 owner decisions

**Status:** Approved — Owner signed off on all 10 recommended defaults on 2026-12-02. Target v0.4.0 freeze date: `2026-12-09`.


| # | Decision and options | Recommended default | Gates |
| --- | --- | --- | --- |
| 1 | Choose a receipt-derived margin or a fixed 5% C-reference budget. Choose whether misses block the release or leave performance owed. | Derive the reference margin from independent attribution receipts. Use a 2% guarded non-inferiority margin and the preregistered 95% analysis. Leave unqualified cells owed. | SFC-006, 007, 036 |
| 2 | Choose mandatory signal masking, a locked vault stack, or a scoped signal-frame exclusion. Set dump policy. | Mask maskable signals within secret ownership. Restore the original mask after clearing owned state. Document fatal synchronous faults and kernel state separately. | SFC-001, 003, 026, 034, 035 |
| 3 | Choose ARM64 Jasmin or audited assembly, and choose release compilers for the portable helpers. | Use Jasmin with the mandatory gates. Retain both architectures and both C helpers. Admit GCC and Clang separately only after linked parity and spill checks. Require independent review for any assembly substitution. | SFC-001, 023, JasminSf018 |
| 4 | Confirm FEAT_DIT absence handling and x86-64 DOITM scope. A broader profile would require a distinct contract. | Refuse the hardened ARM64 profile without verified DIT. Record x86-64 DOITM posture without treating it as a closure condition or claiming hardware timing. | SFC-004, 025 |
| 5 | Choose the analyzer qualification timebox and release treatment if either architecture remains unsupported. | Set the timebox before provisioning. Keep JasminSf018 owed and block the scoped release claim. Any proposed release exception requires a separately approved scope with its original evidence levels. | SFC-002–005, 024, 033–035 |
| 6 | Choose deployment of the direct PRF profile, v1 opener retirement and whether whole-store freshness requires an external anchor. | Admit the direct PRF profile. Keep migration explicit during a bounded window. Remove the production v1 opener in the first release after that window. Require an external anchor for any stronger freshness claim. | SFC-008–010, 027–029, 037 |
| 7 | Choose the Chromium lock approver and refresh cadence. | Assign the release security owner and refresh on every build change. A mismatch remains unmeasured until a new run. | SFC-011, 030 |
| 8 | Approve MT-001 and CAG-26 changes. Choose whether to admit legacy clone or a separate supervisor, and how serial is selected. | Approve raw clone3 with the verified wait class. Keep legacy clone and pidfd_spawn outside this route. Require explicit serial configuration and a result marker. | SFC-014–016, 031, 038 |
| 9 | Decide whether a release requires full L3 P3 convergence or can proceed with P3 owed. | Retain the compiler-trust bans. Permit an explicitly scoped release with P3 owed only after the separate L2 runtime guard and remaining hard gates qualify. | SFC-017–020, 022, 032 |
| 10 | Approve full-wire P-256 tolerance and the v0.4.0 freeze date. | Use the same 2% one-sided paired non-inferiority margin for median and p95. Name a freeze date before integration. | SFC-013, all due fields |
