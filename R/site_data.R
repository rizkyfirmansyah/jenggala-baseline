# Jenggala baseline: reads data/jenggala.sqlite for the website pages.
#   q("SELECT ...")   runs a query and returns a data frame
#   page_data(...)    puts the query results into the page, where assets/jenggala.js draws them
#   num(), pct()      format figures used in sentences

db_path <- "data/jenggala.sqlite"
if (!file.exists(db_path)) stop("data/jenggala.sqlite is missing. Run: python scripts/build_database.py")

q <- function(sql, ...) {
  con <- DBI::dbConnect(RSQLite::SQLite(), db_path, flags = RSQLite::SQLITE_RO)
  on.exit(DBI::dbDisconnect(con))
  DBI::dbGetQuery(con, sql, ...)
}
num <- function(x, digits = 0) formatC(x, format = "f", digits = digits, big.mark = ",")
pct <- function(x, digits = 0) paste0(num(100 * x, digits), "%")
words <- function(n) if (n <= 10) c("no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten")[n + 1] else num(n)
Words <- function(n) { w <- words(n); paste0(toupper(substr(w, 1, 1)), substring(w, 2)) }

page_data <- function(...) {
  json <- jsonlite::toJSON(list(...), dataframe = "rows", na = "null", null = "null", digits = NA, auto_unbox = TRUE)
  cat("```{=html}\n<script type=\"application/json\" id=\"jg-data\">", gsub("</", "<\\/", json, fixed = TRUE), "</script>\n```\n", sep = "")
}

# ---- queries that several pages share. Short column names keep the pages small ----
census_cols <- "farm_households c_ahh, farmers_19_39 c_y, men_19_39 c_ym, women_19_39 c_yw, food_crops c_food, horticulture c_hort,
  estate_crops c_estate, livestock c_live, fishery c_fish, land_using c_land, smallholder c_gurem, managers c_man,
  managers_15_24 c_m15, managers_25_34 c_m25"
land_cols <- "population pop, households hh, area_ha ha, paddy_ha paddy, dryland_ha dry, mixed_ha mixed, farmland_ha farm"

get_districts <- function() q(paste("SELECT district_id id, name n, map_frame frame, cattle_buffalo cattle, subdistricts nk, villages nv,
  no_population nopop, in_sample s,", land_cols, ",", census_cols, "FROM v_district ORDER BY sort_order"))

# a subdistrict split off after the census has no census figures of its own
get_subdistricts <- function() q(paste("SELECT k.subdistrict_id id, k.district_id d, k.name n, k.note, villages nv, no_population nopop,
  in_sample s, left_out x,", land_cols, ",", census_cols, "FROM v_subdistrict k LEFT JOIN census c
  ON c.district_id = k.district_id AND c.census_area = k.census_area AND NOT k.counted_elsewhere JOIN district d ON d.district_id = k.district_id
  ORDER BY d.sort_order, k.subdistrict_id"))

get_villages <- function() q(paste("SELECT v.village_id id, v.district_id d, subdistrict_id k, v.name n,", land_cols, ", in_sample s, is_left_out x,
  a.nearest_town near, a.straight_km near_km, a.low_km ls_lo, a.medium_km ls_me, a.high_km ls_hi,
  t.minutes t, t.road_km km, t.nearest_town town, t.high_km hi, t.unrated_km un, t.off_road_m off
  FROM v_village v JOIN village_access a USING(village_id) LEFT JOIN travel_time t USING(village_id)
  JOIN district d ON d.district_id = v.district_id ORDER BY d.sort_order, v.village_id"))

get_sample <- function() q("SELECT s.village_id id, no o, interviews t, s.women w, s.men m, selection_chance p, source = 'agency' a, backup_village_id b, v.longitude lon, v.latitude lat,
  s.size z, group_draws g, group_size gz, v.farmers_19_39 f, v.population pop, v.area_population apop
  FROM sample s JOIN v_village v USING(village_id) JOIN district d ON d.district_id = v.district_id ORDER BY d.sort_order, no")

get_draws <- function() {
  if (!nrow(q("SELECT 1 FROM sqlite_master WHERE name = 'draw_village'"))) return(data.frame())
  q("SELECT draw_no k, s.village_id id, no o, interviews t, s.women w, s.men m, selection_chance p, source = 'agency' a, backup_village_id b, v.longitude lon, v.latitude lat,
  s.size z, group_draws g, group_size gz, v.farmers_19_39 f, v.population pop, v.area_population apop
  FROM draw_village s JOIN v_village v USING(village_id) JOIN district d ON d.district_id = v.district_id ORDER BY draw_no, d.sort_order, no")
}
get_left_out <- function() q("SELECT l.district_id d, l.subdistrict k, line >= 10000 rule, l.village v, reason why, COUNT(*) nv, COUNT(v.population) nd,
  SUM(v.population) pop, SUM(v.size) y, d.farmers_19_39 all_y
  FROM left_out l JOIN v_village v USING(village_id) JOIN v_district d ON d.district_id = l.district_id GROUP BY line ORDER BY line")

get_products <- function() q("SELECT district_id d, name n, farms v FROM product WHERE rank <= 5 ORDER BY district_id, rank")
get_towns <- function() q("SELECT name n, district_id d, map_frame f, x, y, longitude lon, latitude lat FROM town")
get_frames <- function() q("SELECT map_frame f, width w, height h, units_per_km km FROM map_frame")
get_shapes <- function(levels = c("village", "subdistrict", "district"))
  q(sprintf("SELECT map_frame f, level l, area_id i, path p, label_x x, label_y y FROM map_shape WHERE level IN (%s)",
            paste0("'", levels, "'", collapse = ",")))
# lines for the maps that zoom (encoded polylines, decoded in assets/jenggala.js)
get_boundaries <- function() q("SELECT level l, area_id i, district_id d, line p FROM boundary")
get_roads <- function() q("SELECT district_id d, risk r, group_concat(line, ' ') p FROM road GROUP BY 1, 2")
get_routes <- function() q("SELECT r.village_id i, r.town n, r.line p FROM travel_route r JOIN sample USING(village_id)")
get_settings <- function() { s <- q("SELECT name, value FROM setting"); as.list(setNames(s$value, s$name)) }
