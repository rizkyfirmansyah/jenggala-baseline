# Stage 2 discovery and implementation notes

## Repository and runtime

- Branch: `stage2-refined` (HEAD `89c916a`, currently based on `origin/master`). No commit was created and nothing was pushed.
- Recent commits: `89c916a` Refactor .gitignore and refresh index output; `add798c` Fix processed-file ignore rules; `8984975` Enhance functionality.
- Site language: R/Quarto. Quarto CLI: 1.11.9; installed R `quarto` package: 1.5.1.
- Existing pages before this work: `index.qmd`, `analysis.qmd`, `descriptive.qmd`, `kobo-tracking.qmd`, and `spatial_eval.qmd` (empty). `_quarto.yml` configures a website, writes to `docs/`, renders index/analysis/descriptive/kobo pages, runs `scripts/copy_data_story_docs.R` after a site render, uses Cosmo HTML, and suppresses warnings globally.
- Before replacement, `descriptive.qmd` read `thematic.sqlite` directly, read the private workbook at render time, showed raw-list counts without a counted flag, and left list-versus-census analysis unavailable. It did not use `bps_census_2023.sqlite`.
- No explorer branch was found among local or remote branches.

## Database and quality checks

- `data/processed/bps_census_2023.sqlite` exists. It has 31 pass, 125 warn, and 1 fail rows in `qa_check`.
- Failing row: TTU, `header`: sheet 39 has no header row and uses generated `col_1..col_n` labels.
- Metric dictionary statuses: 707 `label_only`, 6 `needs_review`, 4 `undefined`, 1 `unit_unverified`.
- The district totals in the current youth-farmer table do not reproduce all supplied reference percentages. Kupang and Nagekeo match after rounding; TTS and TTU do not. Values were retained from the database and the mismatch is disclosed. Takalar has no separately reported millennial-farmer total in the extracted layout.
- The failing rounded youth reference checks are: TTS pure women's share 11.9% vs 12.2%, BPS-total women's share 12.2% vs 12.3%, and pure as a share of BPS total 81.2% vs 80.8%; TTU values are 12.9% vs 13.1%, 14.4% vs 14.3%, and 53.9% vs 55.4%, respectively.
- `analysis.qmd` contains the proportional allocation expression `n_h = 530 N_h/N`; it was not edited. This conflicts with 106 per district.

## Boundary discovery and join rates

- A QGIS project, `Jenggala.qgz`, and shapefiles were found under the parent project `data/raw/`. No GeoPackage was found.
- District layer `districts.shp`: 5 polygons, EPSG:4326; fields include `KDEPUM`, `KDPKAB`, and district names.
- Kecamatan layer `subdistrict.shp`: 99 polygons, EPSG:4326; fields include `KDEPUM`, `WADMKC`, and `WADMKK`.
- Village layer `villages.shp`: 871 polygons, EPSG:4326; key `KDEPUM`.
- `villages.KDEPUM` joins to `dukcapil_village.village_id` for 871/871 villages. District and village IDs are administrative keys, not respondent coordinates.
- Direct normalized name matches from kecamatan polygons to `wide_num_agr_hh` values: Kupang 24/24; Nagekeo 7/7; TTS 32/32; TTU 24/24; Takalar 8/12. The latter three exceed the verified census-unit counts (TTS 29, TTU 23, Takalar 7); no aliases were merged. Accordingly, census kecamatan maps and ranked agriculture charts are withheld pending reconciliation.
- The district overview uses the verified census counts supplied in the request (Kupang 24, Nagekeo 7, TTS 29, TTU 23, Takalar 7) and discloses that the current source-name inventory does not reconcile to those counts.
- `kecamatan_crosswalk` has 95 `exact`, 6 `layer_only`, and 4 `census_only` rows. The separate `dukcapil_desa.shp` has 973 features; its `kode_desa_` field matches 0/973 keys in the 871-village database, so its sex and marital fields were not joined.

## Takalar crosswalk

The database crosswalk reports the following layer/census relationships:

| Layer name | Census name | Crosswalk status |
|---|---|---|
| Galesong | Galesong | exact |
| Galesong Selatan | Galesong Selatan | exact |
| Galesong Utara | Galesong Utara | exact |
| Kepulauan Tanakeke | Kepulauan Tanakeke | exact |
| Laikang | — | layer only |
| Mangarabombang | Mangara Bombang | exact |
| Mappakasunggu | Mappakasunggu | exact |
| Pattallassang | Pattallassang | exact |
| Polongbangkeng Selatan | — | layer only |
| Polongbangkeng Timur | — | layer only |
| Polongbangkeng Utara | — | layer only |
| — | Polombangkeng Selatan | census only |
| — | Polombangkeng Utara | census only |
| Sanrobone | Sanrobone | exact |

The five verified no-benchmark kecamatan are Laikang, Mangarabombang, Polongbangkeng Selatan, Polongbangkeng Timur, and Polongbangkeng Utara. They are labeled `not benchmarked`; source rows that appear under conflicting spellings are not used for those units.

## List source checks

- The available workbook has 2,099 rows and no `Dihitung?` field. The page therefore describes workbook rows and does not claim to isolate a counted subset.
- The supplied list reference checks that were computable from the target age field pass: 18–29 counts by district are Kupang 260, Nagekeo 341, TTS 332, TTU 251, Takalar 302 (1,486 total); age missing 239; sex missing 183; under 18 150; age 30+ 224; exactly age 30 is 91; possible-duplicate flags total 80.
- Placeholder-group counts could not be reproduced from a documented workbook indicator, so they are marked unavailable and no group labels are emitted.

## Implementation and remaining limits

- Added `analysis/stage2_prep.R`; it reads the census database and an allow-list of candidate columns, then writes aggregate-only CSVs and simplified village geometry to `data/web/`. It never reads respondent coordinates. `DUKCAPIL_BANDS_CONFIRMED` is `FALSE`.
- Replaced `descriptive.qmd`; all new charts/maps use Plotly with accessible labels. Maps use EPSG:4326 display geometry and district-specific quintile classes. Candidate village counts use polygon fills, with small and complementary cells suppressed. The generated page is about 2.7 MB.
- Removed the old candidate-point layer and its hidden controls from `index.qmd`; the corresponding `docs/index.html` map widget was refreshed in place while retaining the other pre-existing local changes. The stale index execution/search cache was removed.
- Census sex/marital fields, census kecamatan maps/rankings, and census/list coverage ratios remain unavailable for the reasons above. TTS agricultural-household district total has no unambiguous database field. No metric-overrides CSV was present; gurem labels are marked unconfirmed.
- The prep script can reproduce the committed boundary output when the discovered parent `data/raw/villages.shp` exists. That parent GIS directory is outside this script checkout; the aggregate geometry file is included under `data/web/` for rendering this site.
- Existing unrelated working-tree changes in `.env.example` and `.github/workflows/quarto-publish.yml` were left untouched. The pre-existing `docs/index.html` diff was preserved outside the map widget, which was refreshed to remove the candidate-point payload.
