///|
test "M-01 Step 2: 19-step nav_canvas_golden_root deterministic trajectory, incremental==full 0 diff, strictly clean" {
  let traj = @ui_demos.run_nav_canvas_golden_trajectory()
  assert_true(traj.final_app_clean)
  assert_true(traj.final_strictly_clean)
  assert_true(traj.final_old_pool_clean)
  assert_true(traj.final_new_pool_clean)
  assert_eq(traj.steps.length(), 19)
  for step in traj.steps {
    assert_true(step.accepted)
    assert_eq(step.pool_violations, 0)
    assert_eq(step.active_views, step.views.length())
    for v in step.views {
      match v.canvas {
        Some(cv) => assert_eq(cv.ref_diff_pixels, 0)
        None => ()
      }
    }
  }
  let actual_json = traj.to_canonical_json()
  assert_eq(actual_json, @ui_demos.nav_canvas_golden_expected_json())
}
