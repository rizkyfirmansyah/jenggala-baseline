# Reusable Phase 6 sampling calculations. Functions do not load project respondents.

with_sampling_seed <- function(seed, expr) {
  if (length(seed) != 1L || is.na(seed) || seed < 0 || seed != as.integer(seed)) stop("seed must be a non-negative integer")
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = .GlobalEnv)
  on.exit(if (had_seed) assign(".Random.seed", old_seed, envir = .GlobalEnv) else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) rm(".Random.seed", envir = .GlobalEnv), add = TRUE)
  set.seed(as.integer(seed))
  eval(substitute(expr), parent.frame())
}

calculate_sample_size <- function(N = NA_real_, confidence = 0.95, margin_error = 0.05,
                                  p = 0.5, deff = 1, nonresponse = 0) {
  scalar <- function(x) length(x) == 1L && is.numeric(x) && !is.na(x) && is.finite(x)
  if (!scalar(confidence) || confidence <= 0 || confidence >= 1) stop("confidence must be between 0 and 1")
  if (!scalar(margin_error) || margin_error <= 0 || margin_error >= 1) stop("margin_error must be between 0 and 1")
  if (!scalar(p) || p <= 0 || p >= 1) stop("p must be between 0 and 1")
  if (!scalar(deff) || deff < 1) stop("deff must be at least 1")
  if (!scalar(nonresponse) || nonresponse < 0 || nonresponse >= 1) stop("nonresponse must be in [0,1)")
  if (!is.na(N) && (!scalar(N) || N <= 0 || N != floor(N))) stop("N must be a positive integer or NA for unknown")
  z <- stats::qnorm(1 - (1 - confidence) / 2)
  n0 <- z^2 * p * (1 - p) / margin_error^2
  nfpc <- if (is.na(N)) n0 else n0 / (1 + (n0 - 1) / N)
  n_deff <- nfpc * deff
  completed <- ceiling(n_deff)
  selected <- ceiling(completed / (1 - nonresponse))
  data.frame(population_N = if (is.na(N)) NA_real_ else N, confidence = confidence,
    margin_error = margin_error, expected_proportion = p, z_critical = z,
    srs_unadjusted = n0, srs_fpc = nfpc, deff_adjusted_completes = n_deff,
    completed_interview_target = completed, nonresponse_rate = nonresponse,
    selected_contact_target = selected, expected_completes_at_rate = selected * (1 - nonresponse),
    deff = deff, stringsAsFactors = FALSE)
}

largest_remainder <- function(total, shares) {
  if (length(total) != 1L || is.na(total) || total < 0 || total != floor(total)) stop("total must be a non-negative integer")
  if (!length(shares) || any(!is.finite(shares)) || any(shares < 0) || sum(shares) <= 0) stop("shares must be finite, non-negative, and have positive sum")
  quota <- total * shares / sum(shares)
  result <- floor(quota)
  left <- as.integer(total - sum(result))
  if (left > 0) {
    order_idx <- order(-(quota - result), seq_along(shares))
    result[order_idx[seq_len(left)]] <- result[order_idx[seq_len(left)]] + 1L
  }
  as.integer(result)
}

allocate_sample <- function(total, denominator, method = c("proportional", "equal", "minimum_plus_proportional", "custom"),
                            minimum = 0L, custom = NULL) {
  method <- match.arg(method)
  if (is.null(names(denominator)) || any(!nzchar(names(denominator))) || anyDuplicated(names(denominator))) stop("denominator must have unique district/stratum names")
  if (method == "custom") {
    if (is.null(custom) || is.null(names(custom)) || !setequal(names(custom), names(denominator))) stop("custom allocation must name every domain")
    result <- as.integer(custom[names(denominator)])
    if (anyNA(result) || any(result < 0) || any(result != custom[names(denominator)]) || sum(result) != total) stop("custom allocations must be non-negative integers summing to total")
  } else {
    if (!is.finite(total) || total < 0 || total != floor(total)) stop("total must be a non-negative integer")
    if (any(!is.finite(denominator)) || any(denominator < 0)) stop("denominators must be finite and non-negative")
    if (method == "equal") shares <- rep(1, length(denominator))
    if (method == "proportional") shares <- denominator
    if (method == "minimum_plus_proportional") {
      if (length(minimum) == 1L) minimum <- rep(minimum, length(denominator))
      if (length(minimum) != length(denominator) || anyNA(minimum) || any(minimum < 0) || any(minimum != floor(minimum))) stop("minimum must be non-negative integers per domain")
      if (sum(minimum) > total) stop("minimum allocations exceed total")
      shares <- denominator
      result <- minimum + largest_remainder(total - sum(minimum), shares)
    }
    if (method != "minimum_plus_proportional") result <- largest_remainder(total, shares)
  }
  names(result) <- names(denominator)
  data.frame(domain = names(result), allocation = as.integer(result), denominator = as.numeric(denominator),
    over_capacity = result > denominator, method = method, stringsAsFactors = FALSE)
}

allocate_sex <- function(total, verified_frame_counts, method = c("proportional", "50_50", "60_40", "custom"), custom = NULL) {
  method <- match.arg(method)
  if (is.null(names(verified_frame_counts)) || length(verified_frame_counts) != 2L || any(verified_frame_counts < 0)) stop("provide two named, non-negative verified frame counts")
  if (method == "proportional") shares <- verified_frame_counts
  else if (method == "50_50") shares <- setNames(c(.5, .5), names(verified_frame_counts))
  else if (method == "60_40") shares <- setNames(c(.6, .4), names(verified_frame_counts))
  else shares <- custom
  if (is.null(names(shares)) || anyDuplicated(names(shares))) stop("sex shares/counts must be named")
  if (!setequal(names(shares), names(verified_frame_counts))) stop("sex allocation shares must match the two available categories")
  target <- largest_remainder(total, shares)
  available <- as.numeric(verified_frame_counts[names(shares)])
  data.frame(category = names(shares), target = target, available = available,
    shortfall = pmax(0, target - available), excess = pmax(0, available - target),
    available_to_target_ratio = ifelse(target > 0, available / target, NA_real_),
    target_share_of_available = ifelse(available > 0, target / available, NA_real_),
    allocation_method = method, stringsAsFactors = FALSE)
}

assert_approved_design <- function(design) {
  if (!is.list(design) || !identical(design$status, "approved") || !isTRUE(design$locked) ||
      is.null(design$approval_id) || !nzchar(as.character(design$approval_id))) {
    stop("Selection blocked: require approved, locked design and non-empty approval_id")
  }
  invisible(TRUE)
}

validate_psu_frame <- function(frame, id = "psu_id", district = "district", stratum = "stratum",
                              size = "size_measure", status = "psu_status", measure_verified = "measure_verified",
                              geography_status = "geography_status", project_area_verified = "project_area_verified",
                              admin_code_verified = "admin_code_verified") {
  required <- c(id, district, stratum, size, status, measure_verified, geography_status, project_area_verified, admin_code_verified)
  if (!all(required %in% names(frame))) stop("PSU frame missing required fields")
  if (anyNA(frame[[id]]) || any(!nzchar(as.character(frame[[id]]))) || anyDuplicated(frame[[id]])) stop("PSU IDs must be present and unique")
  if (anyNA(frame[[district]]) || anyNA(frame[[stratum]]) || any(!nzchar(as.character(frame[[district]]))) || any(!nzchar(as.character(frame[[stratum]])))) stop("District and stratum must be resolved")
  if (anyNA(frame[[status]]) || any(frame[[status]] != "eligible")) stop("PSU frame includes ineligible, missing, or uncertain units; resolve explicitly before selection")
  if (any(!frame[[geography_status]] %in% c("exact_code", "reviewed_alias"))) stop("PSU geography is missing, unmatched, ambiguous, or unreviewed")
  if (!is.logical(frame[[project_area_verified]]) || anyNA(frame[[project_area_verified]]) || any(!frame[[project_area_verified]])) stop("PSU project-area membership is not verified")
  if (!is.logical(frame[[admin_code_verified]]) || anyNA(frame[[admin_code_verified]]) || any(!frame[[admin_code_verified]])) stop("Stable administrative codes are not verified")
  if (!is.logical(frame[[measure_verified]]) || !is.numeric(frame[[size]]) || anyNA(frame[[measure_verified]]) || any(!frame[[measure_verified]]) || any(!is.finite(frame[[size]])) || any(frame[[size]] <= 0)) stop("PSU size measures must be verified, numeric, finite, and positive")
  invisible(TRUE)
}

pps_systematic_draw <- function(frame, sample_size, seed, id = "psu_id", size = "size_measure") {
  if (!id %in% names(frame) || !size %in% names(frame)) stop("PSU id/size columns missing")
  w <- frame[[size]]; n <- nrow(frame)
  if (anyNA(frame[[id]]) || anyDuplicated(frame[[id]]) || any(!is.finite(w)) || any(w <= 0)) stop("PPS requires unique PSU IDs and positive finite measures")
  if (length(sample_size) != 1L || is.na(sample_size) || sample_size < 1 || sample_size > n || sample_size != floor(sample_size)) stop("sample_size must be an integer in [1, number of PSUs]")
  with_sampling_seed(seed, {
    pi <- rep(NA_real_, n); selected <- integer(); remaining <- seq_len(n); n_left <- as.integer(sample_size)
    repeat {
      probs <- n_left * w[remaining] / sum(w[remaining])
      certainty_local <- which(probs >= 1 - 1e-12)
      if (!length(certainty_local)) break
      certainty <- remaining[certainty_local]
      pi[certainty] <- 1
      selected <- c(selected, certainty)
      remaining <- setdiff(remaining, certainty)
      n_left <- sample_size - length(selected)
      if (n_left == 0L) break
      if (n_left > length(remaining)) stop("certainty handling leaves an invalid residual sample size")
    }
    if (n_left > 0L) {
      residual_w <- w[remaining]
      pi[remaining] <- n_left * residual_w / sum(residual_w)
      interval <- sum(residual_w) / n_left
      start <- stats::runif(1L, min = 0, max = interval)
      points <- start + (0:(n_left - 1L)) * interval
      idx <- findInterval(points, c(0, cumsum(residual_w)), rightmost.closed = FALSE)
      idx <- pmax(1L, pmin(length(remaining), idx))
      draw <- remaining[idx]
      if (anyDuplicated(draw)) stop("systematic PPS produced duplicate PSUs")
      selected <- c(selected, draw)
    }
    if (length(selected) != sample_size || anyNA(pi) || any(pi <= 0 | pi > 1)) stop("PPS probability validation failed")
    ord <- match(selected, seq_len(n)); order_idx <- order(seq_along(selected))
    data.frame(psu_id = frame[[id]], size_measure = w, inclusion_probability = pi,
      selected = seq_len(n) %in% selected,
      selection_order = ifelse(seq_len(n) %in% selected, match(seq_len(n), selected), NA_integer_),
      certainty = pi == 1, stringsAsFactors = FALSE)
  })
}

pps_brewer_draw <- function(frame, sample_size, seed, id = "psu_id", size = "size_measure") {
  if (!requireNamespace("sampling", quietly = TRUE)) stop("Package sampling is required for Brewer PPSWOR")
  if (!id %in% names(frame) || !size %in% names(frame)) stop("PSU id/size columns missing")
  w <- frame[[size]]; n <- nrow(frame)
  if (anyNA(frame[[id]]) || anyDuplicated(frame[[id]]) || any(!is.finite(w)) || any(w <= 0)) stop("PPS requires unique PSU IDs and positive finite measures")
  if (length(sample_size) != 1L || is.na(sample_size) || sample_size < 1 || sample_size > n || sample_size != floor(sample_size)) stop("sample_size must be an integer in [1, number of PSUs]")
  with_sampling_seed(seed, {
    pi <- rep(NA_real_, n); selected <- integer(); remaining <- seq_len(n); n_left <- as.integer(sample_size)
    repeat {
      probs <- n_left * w[remaining] / sum(w[remaining])
      certainty_local <- which(probs >= 1 - 1e-12)
      if (!length(certainty_local)) break
      certainty <- remaining[certainty_local]
      pi[certainty] <- 1; selected <- c(selected, certainty)
      remaining <- setdiff(remaining, certainty); n_left <- sample_size - length(selected)
      if (n_left == 0L) break
      if (n_left > length(remaining)) stop("certainty handling leaves an invalid residual sample size")
    }
    if (n_left > 0L) {
      pi[remaining] <- n_left * w[remaining] / sum(w[remaining])
      residual_draw <- sampling::UPbrewer(pi[remaining])
      selected <- c(selected, remaining[which(residual_draw == 1L)])
    }
    if (length(selected) != sample_size || anyNA(pi) || any(pi <= 0 | pi > 1) || abs(sum(pi) - sample_size) > 1e-8) stop("Brewer PPSWOR probability validation failed")
    data.frame(psu_id = frame[[id]], size_measure = w, inclusion_probability = pi,
      selected = seq_len(n) %in% selected,
      selection_order = ifelse(seq_len(n) %in% selected, match(seq_len(n), selected), NA_integer_),
      certainty = pi == 1, stringsAsFactors = FALSE)
  })
}

select_psus <- function(frame, sample_size, method = c("pps_systematic", "pps_brewer", "equal_probability"),
                        seed, design, id = "psu_id", district = "district", stratum = "stratum",
                        size = "size_measure", status = "psu_status", measure_verified = "measure_verified",
                        geography_status = "geography_status", project_area_verified = "project_area_verified",
                        admin_code_verified = "admin_code_verified",
                        design_version = NA_character_) {
  assert_approved_design(design)
  method <- match.arg(method)
  validate_psu_frame(frame, id, district, stratum, size, status, measure_verified, geography_status, project_area_verified, admin_code_verified)
  if (method == "pps_systematic") base <- pps_systematic_draw(frame, sample_size, seed, id, size)
  else if (method == "pps_brewer") base <- pps_brewer_draw(frame, sample_size, seed, id, size)
  else {
    if (sample_size < 1 || sample_size > nrow(frame) || sample_size != floor(sample_size)) stop("invalid equal-probability sample size")
    selected <- with_sampling_seed(seed, sample.int(nrow(frame), sample_size))
    base <- data.frame(psu_id = frame[[id]], size_measure = frame[[size]],
      inclusion_probability = rep(sample_size / nrow(frame), nrow(frame)),
      selected = seq_len(nrow(frame)) %in% selected,
      selection_order = ifelse(seq_len(nrow(frame)) %in% selected, match(seq_len(nrow(frame)), selected), NA_integer_),
      certainty = FALSE, stringsAsFactors = FALSE)
  }
  base$district <- frame[[district]]; base$stratum <- frame[[stratum]]
  base$geography_status <- frame[[geography_status]]; base$project_area_verified <- frame[[project_area_verified]]
  base$admin_code_verified <- frame[[admin_code_verified]]
  base$measure_source <- if ("measure_source" %in% names(frame)) as.character(frame$measure_source) else NA_character_
  base$selection_method <- method; base$random_seed <- as.integer(seed)
  base$design_version <- design_version; base$selection_timestamp_utc <- format(Sys.time(), tz = "UTC", usetz = TRUE)
  if ("psu_name" %in% names(frame)) base$psu_name <- as.character(frame$psu_name)
  base
}

select_psus_stratified <- function(frame, allocations, method = c("pps_systematic", "pps_brewer", "equal_probability"),
                                   seed, design, id = "psu_id", district = "district", stratum = "stratum",
                                   size = "size_measure", status = "psu_status", measure_verified = "measure_verified",
                                   geography_status = "geography_status", project_area_verified = "project_area_verified",
                                   admin_code_verified = "admin_code_verified",
                                   design_version = NA_character_) {
  assert_approved_design(design)
  method <- match.arg(method)
  validate_psu_frame(frame, id, district, stratum, size, status, measure_verified, geography_status, project_area_verified, admin_code_verified)
  if (is.null(names(allocations)) || anyDuplicated(names(allocations)) || any(allocations < 0) ||
      any(allocations != floor(allocations)) || !setequal(names(allocations), unique(as.character(frame[[stratum]])))) {
    stop("allocations must be named integer counts for every and only observed stratum")
  }
  strata <- sort(names(allocations))
  chunks <- lapply(seq_along(strata), function(i) {
    s <- strata[i]; f <- frame[as.character(frame[[stratum]]) == s, , drop = FALSE]
    if (allocations[[s]] > nrow(f)) stop("Stratum allocation exceeds eligible PSU count: ", s)
    if (allocations[[s]] == 0L) return(NULL)
    select_psus(f, sample_size = allocations[[s]], method = method, seed = as.integer(seed) + i - 1L,
      design = design, id = id, district = district, stratum = stratum, size = size,
      status = status, measure_verified = measure_verified, geography_status = geography_status,
      project_area_verified = project_area_verified, admin_code_verified = admin_code_verified,
      design_version = design_version)
  })
  dplyr::bind_rows(chunks)
}

select_respondents_srs <- function(frame, n_primary, n_reserve = 0L, seed,
                                   id = "respondent_id", eligibility = "eligibility_status",
                                   identity_status = "identity_status", design_version = NA_character_, design) {
  assert_approved_design(design)
  if (!all(c(id, eligibility, identity_status) %in% names(frame))) stop("Respondent frame missing pseudonymous ID, eligibility, or identity-resolution field")
  if (anyNA(frame[[id]]) || any(!nzchar(as.character(frame[[id]]))) || anyDuplicated(frame[[id]])) stop("Pseudonymous respondent IDs must be present and unique")
  if (any(!frame[[eligibility]] %in% c("eligible", "ineligible", "uncertain", "missing"))) stop("Unknown eligibility status")
  if (anyNA(frame[[identity_status]]) || any(frame[[identity_status]] != "verified_unique")) stop("Respondent identity is unresolved; selection requires verified_unique status")
  elig <- frame[frame[[eligibility]] == "eligible", , drop = FALSE]
  if (!nrow(elig)) stop("No explicitly eligible respondents")
  if (anyNA(n_primary) || anyNA(n_reserve) || n_primary < 1 || n_reserve < 0 || n_primary + n_reserve > nrow(elig) ||
      n_primary != floor(n_primary) || n_reserve != floor(n_reserve)) stop("Primary and reserve request exceeds eligible frame or is invalid")
  order <- with_sampling_seed(seed, sample.int(nrow(elig), nrow(elig)))
  pos <- match(seq_len(nrow(elig)), order)
  status <- ifelse(pos <= n_primary, "primary", ifelse(pos <= n_primary + n_reserve, "reserve", "not_selected"))
  out <- data.frame(respondent_id = as.character(elig[[id]]), selection_status = status,
    selection_order = ifelse(status == "not_selected", NA_integer_, pos),
    primary_inclusion_probability = n_primary / nrow(elig),
    reserve_role_probability = n_reserve / nrow(elig),
    eligible_frame_N = nrow(elig), primary_sample_n = as.integer(n_primary), reserve_sample_n = as.integer(n_reserve),
    selection_method = "SRS_with_randomized_reserve_order", random_seed = as.integer(seed),
    design_version = design_version, selection_timestamp_utc = format(Sys.time(), tz = "UTC", usetz = TRUE),
    stringsAsFactors = FALSE)
  if ("psu_id" %in% names(elig)) out$psu_id <- as.character(elig$psu_id)
  if ("district" %in% names(elig)) out$district <- as.character(elig$district)
  out
}

select_respondents_stratified_srs <- function(frame, allocations, n_reserve = NULL, seed,
                                             id = "respondent_id", eligibility = "eligibility_status",
                                             stratum = "stratum", identity_status = "identity_status", design) {
  assert_approved_design(design)
  if (!all(c(id, eligibility, stratum, identity_status) %in% names(frame))) stop("Respondent frame missing required fields")
  if (anyDuplicated(frame[[id]]) || anyNA(frame[[id]]) || any(!nzchar(as.character(frame[[id]])))) stop("Pseudonymous respondent IDs must be present and unique")
  if (any(!frame[[eligibility]] %in% c("eligible", "ineligible", "uncertain", "missing"))) stop("Unknown eligibility status")
  eligible <- frame[frame[[eligibility]] == "eligible", , drop = FALSE]
  if (anyNA(eligible[[stratum]]) || is.null(names(allocations)) || !setequal(names(allocations), unique(as.character(eligible[[stratum]])))) stop("Named allocation required for every eligible stratum")
  if (is.null(n_reserve)) n_reserve <- setNames(rep(0L, length(allocations)), names(allocations))
  if (is.null(names(n_reserve)) || !setequal(names(n_reserve), names(allocations))) stop("Reserve allocation must name each stratum")
  chunks <- lapply(seq_along(allocations), function(i) {
    s <- names(allocations)[i]; f <- eligible[as.character(eligible[[stratum]]) == s, , drop = FALSE]
    if (allocations[[s]] + n_reserve[[s]] > nrow(f)) stop("Respondent allocation exceeds eligible stratum: ", s)
    if (allocations[[s]] == 0L && n_reserve[[s]] == 0L) return(NULL)
    ans <- select_respondents_srs(f, allocations[[s]], n_reserve[[s]], as.integer(seed) + i - 1L,
      id = id, eligibility = eligibility, identity_status = identity_status,
      design_version = if (is.null(design$design_version)) NA_character_ else design$design_version, design = design)
    ans$stratum <- s
    ans
  })
  dplyr::bind_rows(chunks)
}

calculate_design_weights <- function(pi_psu, pi_respondent_conditional) {
  if (length(pi_psu) != length(pi_respondent_conditional) || !length(pi_psu) ||
      any(!is.finite(pi_psu)) || any(!is.finite(pi_respondent_conditional)) ||
      any(pi_psu <= 0 | pi_psu > 1) || any(pi_respondent_conditional <= 0 | pi_respondent_conditional > 1)) {
    stop("Valid nonzero PSU and conditional respondent inclusion probabilities are required")
  }
  w <- 1 / (pi_psu * pi_respondent_conditional)
  ess <- sum(w)^2 / sum(w^2)
  data.frame(weight = w, diagnostics_min = min(w), diagnostics_max = max(w), diagnostics_mean = mean(w),
    diagnostics_median = stats::median(w), diagnostics_cv = stats::sd(w) / mean(w), effective_sample_size = ess,
    weight_design_effect = length(w) / ess)
}

build_sensitivity_grid <- function(N = 4000, confidences = .95, margins = c(.04, .05, .06),
                                   proportions = .5, deffs = c(1.3, 1.5, 2),
                                   nonresponses = c(.05, .10, .15), respondents_per_psu = 10L) {
  g <- expand.grid(margin_error = margins, deff = deffs, nonresponse = nonresponses,
                   confidence = confidences, p = proportions, KEEP.OUT.ATTRS = FALSE)
  out <- lapply(seq_len(nrow(g)), function(i) calculate_sample_size(N = N,
    confidence = g$confidence[i], margin_error = g$margin_error[i], p = g$p[i],
    deff = g$deff[i], nonresponse = g$nonresponse[i]))
  calc <- do.call(rbind, out)[, c("completed_interview_target", "selected_contact_target", "expected_completes_at_rate")]
  cbind(g, calc, estimated_psu_count = ceiling(calc$completed_interview_target / respondents_per_psu),
        respondents_per_psu = respondents_per_psu)
}

build_fieldwork_calendar <- function(target_interviews, start_date, interviews_per_enumerator_day,
                                    enumerators, working_weekdays = c(1L, 2L, 3L, 4L, 5L, 6L)) {
  if (length(target_interviews) != 1L || is.na(target_interviews) || target_interviews < 0 || target_interviews != floor(target_interviews)) stop("target_interviews must be a non-negative integer")
  if (length(interviews_per_enumerator_day) != 1L || !is.finite(interviews_per_enumerator_day) || interviews_per_enumerator_day <= 0) stop("daily productivity must be positive")
  if (length(enumerators) != 1L || is.na(enumerators) || enumerators < 1 || enumerators != floor(enumerators)) stop("enumerators must be a positive integer")
  start_date <- as.Date(start_date)
  if (is.na(start_date) || any(!working_weekdays %in% 1:7)) stop("Provide a valid start date and weekdays (Mon=1,...,Sun=7)")
  capacity <- enumerators * interviews_per_enumerator_day
  days_needed <- ceiling(target_interviews / capacity)
  dates <- seq(start_date, by = "day", length.out = max(1L, days_needed * 2L + 14L))
  dates <- dates[as.integer(format(dates, "%u")) %in% working_weekdays]
  dates <- head(dates, days_needed)
  daily <- largest_remainder(target_interviews, rep(1, max(1L, days_needed)))
  data.frame(work_day = seq_along(dates), date = dates, planned_interviews = daily,
    enumerators = enumerators, interviews_per_enumerator_day = interviews_per_enumerator_day,
    capacity = capacity, stringsAsFactors = FALSE)
}

new_fieldwork_monitoring_template <- function() {
  data.frame(selection_key = character(), district = character(), psu_id = character(),
    selection_status = character(), contact_attempt = integer(), interview_status = character(),
    outcome_reason = character(), reserve_activation = logical(), replacement_of_key = character(),
    supervisor_check = character(), quality_flag = character(), event_timestamp = character(),
    stringsAsFactors = FALSE)
}
