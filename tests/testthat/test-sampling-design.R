source(file.path(project_root, "R", "sampling_design.R"))

testthat::test_that("sample size stages follow documented formulas", {
  x <- calculate_sample_size(N = 4000, confidence = .95, margin_error = .05, p = .5, deff = 1.5, nonresponse = .10)
  testthat::expect_equal(x$srs_unadjusted, 384.1459, tolerance = .01)
  testthat::expect_equal(x$completed_interview_target, 526L)
  testthat::expect_equal(x$selected_contact_target, 585L)
  testthat::expect_equal(x$expected_completes_at_rate, 526.5, tolerance = .01)
  testthat::expect_error(calculate_sample_size(margin_error = 0), "margin_error")
  testthat::expect_error(calculate_sample_size(deff = .8), "deff")
  testthat::expect_error(calculate_sample_size(nonresponse = 1), "nonresponse")
})

testthat::test_that("integer allocations reconcile, including minimum and custom cases", {
  den <- c(A = 60, B = 30, C = 10)
  p <- allocate_sample(17, den, "proportional")
  testthat::expect_equal(sum(p$allocation), 17L)
  testthat::expect_equal(p$allocation, c(10L, 5L, 2L))
  e <- allocate_sample(11, den, "equal")
  testthat::expect_equal(sum(e$allocation), 11L)
  m <- allocate_sample(10, den, "minimum_plus_proportional", minimum = 1)
  testthat::expect_equal(sum(m$allocation), 10L)
  testthat::expect_true(all(m$allocation >= 1L))
  testthat::expect_error(allocate_sample(2, den, "minimum_plus_proportional", minimum = 1), "exceed")
  sex <- allocate_sex(21, c(F = 405, M = 423), "50_50")
  testthat::expect_equal(sum(sex$target), 21L)
  testthat::expect_true(all(sex$shortfall == 0L))
})

testthat::test_that("selection requires approved and locked design", {
  design <- list(status = "draft", locked = FALSE, approval_id = "")
  psu <- data.frame(psu_id = letters[1:4], district = rep("D", 4), stratum = rep("S", 4),
    size_measure = 1, psu_status = "eligible", measure_verified = TRUE)
  testthat::expect_error(select_psus(psu, 2, seed = 42, design = design), "Selection blocked")
  testthat::expect_error(select_respondents_srs(data.frame(respondent_id = "x", eligibility_status = "eligible"),
    1, seed = 1, design = design), "Selection blocked")
})

testthat::test_that("PSU selection is reproducible and preserves first-order probabilities", {
  design <- list(status = "approved", locked = TRUE, approval_id = "SYNTHETIC-QA-ONLY")
  psu <- data.frame(psu_id = paste0("P", 1:5), district = rep("D", 5), stratum = rep("S", 5),
    size_measure = c(100, 1, 1, 1, 1), psu_status = "eligible", measure_verified = TRUE,
    geography_status = "exact_code", project_area_verified = TRUE, admin_code_verified = TRUE,
    measure_source = "synthetic fixture")
  a <- select_psus(psu, 2, "pps_systematic", seed = 4, design = design)
  b <- select_psus(psu, 2, "pps_systematic", seed = 4, design = design)
  testthat::expect_equal(a[c("psu_id", "inclusion_probability", "selected", "selection_order")],
                        b[c("psu_id", "inclusion_probability", "selected", "selection_order")])
  testthat::expect_equal(sum(a$selected), 2L)
  testthat::expect_equal(a$inclusion_probability[a$psu_id == "P1"], 1)
  testthat::expect_true(all(a$inclusion_probability > 0 & a$inclusion_probability <= 1))
  testthat::expect_equal(sum(a$inclusion_probability), 2, tolerance = 1e-10)
  testthat::expect_true(all(a$certainty == (a$inclusion_probability == 1)))
  a2 <- select_psus(psu, 2, "pps_systematic", seed = 5, design = design)
  testthat::expect_false(identical(a$psu_id[a$selected], a2$psu_id[a2$selected]))
  brewer <- select_psus(psu, 2, "pps_brewer", seed = 31, design = design)
  brewer2 <- select_psus(psu, 2, "pps_brewer", seed = 31, design = design)
  testthat::expect_equal(brewer$selected, brewer2$selected)
  testthat::expect_equal(sum(brewer$selected), 2L)
  testthat::expect_equal(sum(brewer$inclusion_probability), 2, tolerance = 1e-8)
  testthat::expect_equal(brewer$inclusion_probability[brewer$psu_id == "P1"], 1)
  testthat::expect_error(select_psus(transform(psu, size_measure = 0), 2, seed = 4, design = design), "positive")
  testthat::expect_error(select_psus(transform(psu, psu_status = "uncertain"), 2, seed = 4, design = design), "uncertain")
  testthat::expect_error(select_psus(transform(psu, geography_status = "ambiguous"), 2, seed = 4, design = design), "geography")
  testthat::expect_error(select_psus(transform(psu, admin_code_verified = FALSE), 2, seed = 4, design = design), "codes")
})

testthat::test_that("stratified PSU selection respects fixed stratum allocations", {
  design <- list(status = "approved", locked = TRUE, approval_id = "SYNTHETIC-QA-ONLY")
  frame <- data.frame(psu_id = paste0("P", 1:8), district = rep(c("D1", "D2"), each = 4),
    stratum = rep(c("A", "B"), each = 4), size_measure = c(2, 3, 4, 5, 5, 4, 3, 2),
    psu_status = "eligible", measure_verified = TRUE, geography_status = "exact_code",
    project_area_verified = TRUE, admin_code_verified = TRUE)
  draw <- select_psus_stratified(frame, c(A = 1, B = 2), "pps_systematic", seed = 9, design = design)
  testthat::expect_equal(sum(draw$selected), 3L)
  testthat::expect_equal(sum(draw$selected[draw$stratum == "A"]), 1L)
  testthat::expect_equal(sum(draw$selected[draw$stratum == "B"]), 2L)
  testthat::expect_equal(sum(draw$inclusion_probability[draw$stratum == "A"]), 1, tolerance = 1e-9)
  testthat::expect_equal(sum(draw$inclusion_probability[draw$stratum == "B"]), 2, tolerance = 1e-9)
})

testthat::test_that("respondent primary and reserve roles are reproducible and exclusive", {
  design <- list(status = "approved", locked = TRUE, approval_id = "SYNTHETIC-QA-ONLY")
  frame <- data.frame(respondent_id = paste0("R", 1:10), eligibility_status = c(rep("eligible", 8), "uncertain", "ineligible"),
    identity_status = "verified_unique", stratum = rep(c("A", "B"), 5))
  a <- select_respondents_srs(frame, n_primary = 3, n_reserve = 2, seed = 99, design = design)
  b <- select_respondents_srs(frame, n_primary = 3, n_reserve = 2, seed = 99, design = design)
  testthat::expect_equal(a[c("respondent_id", "selection_status", "selection_order", "primary_inclusion_probability")],
                        b[c("respondent_id", "selection_status", "selection_order", "primary_inclusion_probability")])
  testthat::expect_equal(sum(a$selection_status == "primary"), 3L)
  testthat::expect_equal(sum(a$selection_status == "reserve"), 2L)
  testthat::expect_equal(sum(a$selection_status == "not_selected"), 3L)
  testthat::expect_true(all(a$primary_inclusion_probability == 3/8))
  testthat::expect_true(!any(a$respondent_id %in% c("R9", "R10")))
  testthat::expect_error(select_respondents_srs(transform(frame, identity_status = "unresolved"), 1,
    seed = 2, design = design), "verified_unique")
  strata <- select_respondents_stratified_srs(frame, allocations = c(A = 2, B = 1), n_reserve = c(A = 1, B = 1), seed = 7, design = design)
  testthat::expect_equal(sum(strata$selection_status == "primary"), 3L)
  testthat::expect_equal(sum(strata$selection_status == "reserve"), 2L)
})

testthat::test_that("weights require positive probabilities and report design diagnostics", {
  w <- calculate_design_weights(c(.5, .25), c(.5, .5))
  testthat::expect_equal(w$weight, c(4, 8))
  testthat::expect_true(all(w$effective_sample_size > 1 & w$effective_sample_size <= 2))
  testthat::expect_error(calculate_design_weights(0, .5), "nonzero")
})

testthat::test_that("fieldwork calendar observes working weekdays and capacity", {
  cal <- build_fieldwork_calendar(10, "2026-11-30", interviews_per_enumerator_day = 2, enumerators = 2)
  testthat::expect_equal(sum(cal$planned_interviews), 10L)
  testthat::expect_true(all(as.integer(format(cal$date, "%u")) %in% 1:6))
  testthat::expect_equal(nrow(cal), 3L)
})

testthat::test_that("sensitivity grid records PSU counts and assumption combinations", {
  x <- build_sensitivity_grid(N = 4000, margins = c(.04, .05), deffs = c(1.3, 1.5),
    nonresponses = c(.05, .10), respondents_per_psu = 10)
  testthat::expect_equal(nrow(x), 8L)
  testthat::expect_equal(x$selected_contact_target[x$margin_error == .05 & x$deff == 1.5 & x$nonresponse == .10], 585L)
  testthat::expect_equal(x$estimated_psu_count[x$margin_error == .05 & x$deff == 1.5 & x$nonresponse == .10], 53L)
})
