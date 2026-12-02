# Data Story source catalogue

| Source | Project location | Fields/layers used | Coverage and known limits |
|---|---|---|---|
| SQLite village table | `agricultural_villages.sqlite`, `village_data` | `KDEPUM`, `WADMKC`, `WADMKD`, `WADMKK`, `district`, `jumlah_penduduk`, `jumlah_kk`, `kepadatan_penduduk` | 874 rows in five district labels; population is non-missing in 857 rows overall; household counts in 855. No reference-year field was identified. |
| SQLite district context | `agricultural_villages.sqlite`, `district_context_metrics` | `district`, `district_key`, `category`, `source_file`, `source_sheet`, `source_level`, `metric`, `value_text`, `value_numeric` | 787 records. Availability and definitions vary by district, category, sheet, and metric. |
| Validated administrative boundaries | `data/processed/admin_boundaries.gpkg` | `villages_validated`, `districts_validated` | 874 village features and 5 district features; WGS 84. |
| Thematic road lines | `data/processed/thematic_layers.gpkg` | `osm_roads` | 23,963 lines in the source layer; WGS 84. Mapped presence is not road quality or access. |
| Requested raw spatial layers | `data/raw/villages.parquet`, `roads.parquet`, `rivers.parquet` | Not available | `data/raw/` is absent from the workspace. No river layer was found in the available processed GeoPackages. |

Agricultural categories shown are Food Crop, Paddy, Secondary Food Crops, Horticulture, Estate Crop, Livestock, Fishery, and Aquaculture. Values are only displayed for a single exact source-sheet/metric combination; the database source catalogue remains necessary for other analytical uses.
