8348d2f, no file changes. moon test --target native ./src README.mbt.md -v
skipping path `README.mbt.md` because it is not a package in the current work context.
./_build/native/debug/test/fluxionlab/basis/basis.blackbox_test.exe upstream_contract_test.mbt:0-5/basis_test.mbt:0-1
[fluxionlab/basis] test upstream_contract_test.mbt:75 ("wire handoff keeps a shared paragraph alive through the last scene update") ok
[fluxionlab/basis] test upstream_contract_test.mbt:139 ("changing only the scene generation rebinds a cached layout frame") ok
[fluxionlab/basis] test upstream_contract_test.mbt:181 ("layout, scene and input reject an owner being disposed by a common parent") ok
[fluxionlab/basis] test upstream_contract_test.mbt:212 ("hiding and showing an owned row keeps its identity and rearms its text") ok
[fluxionlab/basis] test upstream_contract_test.mbt:260 ("queued list insertions attach layout, scene and input to the row owner") ok
[fluxionlab/basis] test basis_test.mbt:2 ("workspace smoke check linking @delta, @layout, and @locus") ok
Total tests: 6, passed: 6, failed: 0.
exit=0
Mutate README assertion to 0.0.bad, repeat.
skipping path `README.mbt.md` because it is not a package in the current work context.
./_build/native/debug/test/fluxionlab/basis/basis.blackbox_test.exe upstream_contract_test.mbt:0-5/basis_test.mbt:0-1
[fluxionlab/basis] test upstream_contract_test.mbt:75 ("wire handoff keeps a shared paragraph alive through the last scene update") ok
[fluxionlab/basis] test upstream_contract_test.mbt:139 ("changing only the scene generation rebinds a cached layout frame") ok
[fluxionlab/basis] test upstream_contract_test.mbt:181 ("layout, scene and input reject an owner being disposed by a common parent") ok
[fluxionlab/basis] test upstream_contract_test.mbt:212 ("hiding and showing an owned row keeps its identity and rearms its text") ok
[fluxionlab/basis] test upstream_contract_test.mbt:260 ("queued list insertions attach layout, scene and input to the row owner") ok
[fluxionlab/basis] test basis_test.mbt:2 ("workspace smoke check linking @delta, @layout, and @locus") ok
Total tests: 6, passed: 6, failed: 0.
exit=0
ln -s ../README.mbt.md src/README.mbt.md; moon test --target native ./src -v
./_build/native/debug/test/fluxionlab/basis/basis.blackbox_test.exe upstream_contract_test.mbt:0-5/basis_test.mbt:0-1/README.mbt.md:0-1
[fluxionlab/basis] test upstream_contract_test.mbt:75 ("wire handoff keeps a shared paragraph alive through the last scene update") ok
[fluxionlab/basis] test upstream_contract_test.mbt:139 ("changing only the scene generation rebinds a cached layout frame") ok
[fluxionlab/basis] test upstream_contract_test.mbt:181 ("layout, scene and input reject an owner being disposed by a common parent") ok
[fluxionlab/basis] test upstream_contract_test.mbt:212 ("hiding and showing an owned row keeps its identity and rearms its text") ok
[fluxionlab/basis] test upstream_contract_test.mbt:260 ("queued list insertions attach layout, scene and input to the row owner") ok
[fluxionlab/basis] test basis_test.mbt:2 ("workspace smoke check linking @delta, @layout, and @locus") ok
[fluxionlab/basis] test README.mbt.md:11 ("readme: workspace baseline") failed: src/README.mbt.md:12:3-12:41@fluxionlab/basis FAILED: `"0.1.0" != "0.0.bad"`
diff:
-"0.1.0" +"0.0.bad"
Total tests: 7, passed: 6, failed: 1.
exit=2
Initial CI before fixing README discovery
bash scripts/ci.sh
skipping path `README.mbt.md` because it is not a package in the current work context.
Total tests: 14, passed: 14, failed: 0.
skipping path `README.mbt.md` because it is not a package in the current work context.
Total tests: 14, passed: 14, failed: 0.
skipping path `README.mbt.md` because it is not a package in the current work context.
Total tests: 14, passed: 14, failed: 0.
bash scripts/ci.sh  82.58s user 33.14s system 95% cpu 2:01.41 total
exit=0
