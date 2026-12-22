--- moon test native ---
./_build/native/debug/test/fluxionlab/basis/basis.blackbox_test.exe upstream_contract_test.mbt:0-7/basis_test.mbt:0-1/README.mbt.md:0-3
[fluxionlab/basis] test upstream_contract_test.mbt:75 ("wire handoff keeps a shared paragraph alive through the last scene update") ok
[fluxionlab/basis] test upstream_contract_test.mbt:139 ("changing only the scene generation rebinds a cached layout frame") ok
[fluxionlab/basis] test upstream_contract_test.mbt:181 ("layout, scene and input reject an owner being disposed by a common parent") ok
[fluxionlab/basis] test upstream_contract_test.mbt:212 ("hiding and showing an owned row keeps its identity and rearms its text") ok
[fluxionlab/basis] test upstream_contract_test.mbt:260 ("queued list insertions attach layout, scene and input to the row owner") ok
[fluxionlab/basis] test upstream_contract_test.mbt:306 ("A to B to A cancels the first pending scene retirement before drain") ok
[fluxionlab/basis] test upstream_contract_test.mbt:325 ("four-upstream contract: delta Scoped*, layout ShapedTextId pool seam, locus validate_frame_view, headless FenwickSizes/SpanMaxTree") ok
[fluxionlab/basis] test basis_test.mbt:2 ("workspace smoke check linking @delta, @layout, and @locus") ok
[fluxionlab/basis] test README.mbt.md:21 ("readme: workspace baseline") ok
[fluxionlab/basis] test README.mbt.md:34 ("readme: press and close three business roots") ok
[fluxionlab/basis] test README.mbt.md:125 ("readme: composable ui card with zero ignore") ok
Total tests: 11, passed: 11, failed: 0.
--- moon test js ---
/Users/draco/.nvm/versions/node/v26.13.0/bin/node --enable-source-maps ./_build/js/debug/test/fluxionlab/basis/basis.blackbox_test.js upstream_contract_test.mbt:0-7/basis_test.mbt:0-1/README.mbt.md:0-3
[fluxionlab/basis] test upstream_contract_test.mbt:75 ("wire handoff keeps a shared paragraph alive through the last scene update") ok
[fluxionlab/basis] test upstream_contract_test.mbt:139 ("changing only the scene generation rebinds a cached layout frame") ok
[fluxionlab/basis] test upstream_contract_test.mbt:181 ("layout, scene and input reject an owner being disposed by a common parent") ok
[fluxionlab/basis] test upstream_contract_test.mbt:212 ("hiding and showing an owned row keeps its identity and rearms its text") ok
[fluxionlab/basis] test upstream_contract_test.mbt:260 ("queued list insertions attach layout, scene and input to the row owner") ok
[fluxionlab/basis] test upstream_contract_test.mbt:306 ("A to B to A cancels the first pending scene retirement before drain") ok
[fluxionlab/basis] test upstream_contract_test.mbt:325 ("four-upstream contract: delta Scoped*, layout ShapedTextId pool seam, locus validate_frame_view, headless FenwickSizes/SpanMaxTree") ok
[fluxionlab/basis] test basis_test.mbt:2 ("workspace smoke check linking @delta, @layout, and @locus") ok
[fluxionlab/basis] test README.mbt.md:21 ("readme: workspace baseline") ok
[fluxionlab/basis] test README.mbt.md:34 ("readme: press and close three business roots") ok
[fluxionlab/basis] test README.mbt.md:125 ("readme: composable ui card with zero ignore") ok
Total tests: 11, passed: 11, failed: 0.
--- moon test wasm-gc ---
moonrun '--test-args=upstream_contract_test.mbt:0-7/basis_test.mbt:0-1/README.mbt.md:0-3' ./_build/wasm-gc/debug/test/fluxionlab/basis/basis.blackbox_test.wasm --
[fluxionlab/basis] test upstream_contract_test.mbt:75 ("wire handoff keeps a shared paragraph alive through the last scene update") ok
[fluxionlab/basis] test upstream_contract_test.mbt:139 ("changing only the scene generation rebinds a cached layout frame") ok
[fluxionlab/basis] test upstream_contract_test.mbt:181 ("layout, scene and input reject an owner being disposed by a common parent") ok
[fluxionlab/basis] test upstream_contract_test.mbt:212 ("hiding and showing an owned row keeps its identity and rearms its text") ok
[fluxionlab/basis] test upstream_contract_test.mbt:260 ("queued list insertions attach layout, scene and input to the row owner") ok
[fluxionlab/basis] test upstream_contract_test.mbt:306 ("A to B to A cancels the first pending scene retirement before drain") ok
[fluxionlab/basis] test upstream_contract_test.mbt:325 ("four-upstream contract: delta Scoped*, layout ShapedTextId pool seam, locus validate_frame_view, headless FenwickSizes/SpanMaxTree") ok
[fluxionlab/basis] test basis_test.mbt:2 ("workspace smoke check linking @delta, @layout, and @locus") ok
[fluxionlab/basis] test README.mbt.md:21 ("readme: workspace baseline") ok
[fluxionlab/basis] test README.mbt.md:34 ("readme: press and close three business roots") ok
[fluxionlab/basis] test README.mbt.md:125 ("readme: composable ui card with zero ignore") ok
Total tests: 11, passed: 11, failed: 0.
