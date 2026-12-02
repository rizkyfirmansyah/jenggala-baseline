# Data Story methodology

## Scope

The publication describes the five Jenggala intervention districts using the SQLite database and validated processed GeoPackages available in this repository. The specified `data/raw/villages.parquet`, `data/raw/roads.parquet`, and `data/raw/rivers.parquet` are not present. The story therefore uses validated village and district boundaries and the `osm_roads` layer in `data/processed/thematic_layers.gpkg`; river coverage is unavailable.

## Population and settlements

`village_data` contributes `jumlah_penduduk`, `jumlah_kk`, and `kepadatan_penduduk`, with administrative codes and names. District totals sum non-missing population and household values. Missing values remain missing; the reported record coverage is shown beside each total. The table has no explicit reference-year field. District area is calculated from the five validated district geometries transformed to equal-area CRS EPSG:6933. The displayed recorded-population-per-area value divides the available population sum by full district area and is partial when source values are missing. Village density values are not averaged.

## Agriculture

The database contains 787 `district_context_metrics` records with source file, source sheet, source level, metric, text value, numeric value, category, and district identifiers. The displayed comparison selects the exact combination `source_sheet = agr_hh_corporation_subsector`, `source_level = District`, `metric = Agricultural_Households`, for eight specified categories. No records are imputed as zero. The selected measure is a source-defined agricultural-household count; category totals are not added because a household may be represented in multiple categories. Other metrics and sheets are not merged because definitions, units, and reference periods may differ.

## Geography and map

The map uses `villages_validated` (874 features) and `districts_validated` (5 features) from `admin_boundaries.gpkg`, plus `osm_roads` from `thematic_layers.gpkg`. All map geometries use WGS 84. Roads and village boundaries are simplified for display. Roads are selected by intersection with project districts. Road presence does not indicate quality or access. No rivers are displayed because no river source layer was found. The map uses CartoDB Positron tiles.

## Interpretation

Descriptive evidence is separated from programmatic implications. The page makes no inference about youth population from total population, no causal claims, and no claim that household counts measure production, area, productivity, or income. Youth, gender, climate, market-access, and institutional questions are framed as priorities for direct baseline measurement.
