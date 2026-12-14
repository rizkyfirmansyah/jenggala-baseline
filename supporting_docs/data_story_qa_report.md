# Data Story quality assurance report

## Checks completed

- SQLite tables and columns were inspected. `village_data` contains the three requested demographic fields plus administrative codes/names; `district_context_metrics` contains all nine requested metadata/value fields.
- SQLite row counts: 874 village rows and 787 district context metric rows.
- `village_data` demographic coverage: population available for 857/874 rows; households for 855/874 rows. Missing values were preserved.
- Validated GeoPackage layers were inspected with `sf`: 874 village boundary features, five district boundary features, and WGS 84 CRS. Thematic GeoPackage contains an `osm_roads` layer with 23,963 features. No river layer was identified.
- Agricultural records were inspected by category, source sheet, metric, source level, and district. The published comparison restricts to one exact definition and leaves unmatched district/category combinations blank.
- The selected agricultural-household measure has matched values for Kabupaten Kupang, Nagekeo, and Takalar; no matching values were found for Timor Tengah Selatan or Timor Tengah Utara. The story limits cross-district comparison accordingly.
- Density uses summed available population divided by district area measured in equal-area EPSG:6933; village density values are not averaged.

## Limitations and items requiring source data

- The requested raw Parquet village/road/river layers are unavailable; river coverage cannot be mapped or summarized.
- Population and household source reference year is not explicit in the inspected table. District population totals and derived densities are context estimates, with incomplete row coverage.
- Agricultural metric availability and source definitions vary. A complete comparable five-district profile cannot be derived from one consistent agricultural-household category measure.
- No validated youth population denominator or direct measures of gender participation, climate exposure/adaptation, market access, or livelihood income are established by these data.

## Publication verification

`quarto render` completed successfully from the project root. The project output directory is `docs/`. The output contains the two requested analytical pages (`index.html` and `analysis.html`), their supporting site assets, and all three Markdown support documents copied by the post-render hook. No other HTML analytical page was produced. The Data Story map and charts render in `index.html`; the Sampling Decisions content renders in `analysis.html`.
