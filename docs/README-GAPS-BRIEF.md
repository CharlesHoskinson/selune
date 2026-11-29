# Brief: fix the README gaps

Follow tokenoptimizer throughout (rg -n first, read 40-to-120-line windows, compact output).
Write every rm target as "${VAR:?}" or as a literal path.

Owner request: work through the gaps in /home/hoskinson/moonbit-agentic-platform/docs/README-GAPS.md. They number about 120: deep-dive entries 1 to 91 and lineage entries G1 to G30. Each gap is something the README claimed that the code does not do, does only partly, or does only in tests.

Order: work severity A (entries 1 to 36, plus 91) first, then B (37 to 75), then C (76 to 90), then G1 to G30. Entry 91 is quick and blocks a verification run: `libs/mcp/moon.work` lacks `../identity`, so `(cd libs/mcp && moon run --target native cmd/test_stateless)` fails to resolve `hoskinson/agentic_identity`.

How to work each gap:
- Fix the code, tests, specs or docs so the behaviour exists and is checked. Use each entry's "suggested resolution" as the starting point.
- Prove the fix with a real run: moon test / moon check / moon prove / the named command. Record the exact command and its result line.
- If a gap needs an owner decision, for example whether a feature should exist at all, mark it NEEDS-OWNER with a one-line question and move on.
- Append the outcome to /home/hoskinson/moonbit-agentic-platform/docs/README-GAPS-PROGRESS.md as one line per gap: id, FIXED or NEEDS-OWNER or WONTFIX, files changed, verifying command and its result.

Rules:
- Do not edit README.md, mars-site/ or site/mars-3d/. The lead in the SeluneCraft Playtest tab is rewriting those from the code and will pick up your fixes from README-GAPS-PROGRESS.md.
- Never create, modify, rename or delete files under held_out_tests/, and never hand-edit status or verdict fields in any obligations.mars (repo AGENTS.md invariants).
- Add no Python. All platform logic stays MoonBit.
- Ad-hoc runs of `libs/sim` `cmd -- dst N` overwrite the checked-in libs/sim/dst-report.json. Do not leave it modified; that overwrite is itself one of the gaps.
- Do not commit, push or create branches. The owner decides commits.
- Cap heavy runs with systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G. Run no cargo build or cargo test on this machine.
- Use only the 10 evidence words (proved, passed, failed, disproved, counterexample, timeout, unknown, unsupported, cancelled, tool-error) when reporting results.

Report at the end, in plain words: how many gaps are FIXED, NEEDS-OWNER and WONTFIX, and the NEEDS-OWNER questions.
