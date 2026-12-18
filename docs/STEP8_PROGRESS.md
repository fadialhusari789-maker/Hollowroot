# Step 8 progress (combined build + Gemini round 2/3 art)

Branch: claude/project-thread-eoelxy (base = PR #17 branch + PR #16 merged; #13 #14 #15 #12 #11 #10 #9 are already inside #17).

Done
- Merge of PR #17 (step 7) + PR #16 (Gemini creatures). Conflicts fixed (registry, items_step6dc.json, tests 6dc, shots 6dc, CI list).
- tools/import_gemini_round2.py (re-runnable): tiles (83), 15 creature sheets (12 wild + 3 mini-bosses), 25 objects, 60+ item icons, fx strips, 3 backgrounds -> art/*, data/sprites.json, data/gemini_round2_report.json.
- Wired: dart fx, marsh/autumn/clockwork backgrounds (layer "lift" option, dip on marsh/autumn).
- tests/run_tests_8.gd (in CI). All suites pass.

Left (all done except Fadi test)
- docs (GEMINI_ROUND2.md), CREDITS.md, step 8 test script, art problem list
- build zips into /mnt/project-files/hollowroot/builds/step8/
- open the combined PR (do not merge to main)

Update: builds in /mnt/project-files/hollowroot/builds/step8/ (windows, linux, web). Test script docs/STEP8_TEST_SCRIPT.md. Art gaps: docs/GEMINI_ROUND2.md. PR #18 (draft, do not merge to main until Fadi says).
