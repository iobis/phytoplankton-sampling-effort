library(DBI)
library(duckdb)
library(dplyr)
library(h3)
library(ggplot2)
library(sf)
library(rnaturalearth)

options(scipen = 10000)

con <- dbConnect(duckdb::duckdb())

df <- dbGetQuery(con, "
    install icu;
    load icu;
    install h3 from community;
    load h3;

    select
      h3,
      count(distinct concat(year, '-', month)) / h3_cell_area(h3, 'km^2') * h3_get_hexagon_area_avg(3, 'km^2') as effort
    from(
      select
        h3_latlng_to_cell_string(interpreted.decimalLatitude, interpreted.decimalLongitude, 3) as h3,
        extract(year from to_timestamp(interpreted.date_mid / 1000)) as year,
        extract(month from to_timestamp(interpreted.date_mid  / 1000)) as month
      from read_parquet('/Volumes/acasis/occurrence/*.parquet')
      where (
        interpreted.classid == 17329 or
        interpreted.subphylumid = 1648767 or
        interpreted.kingdomid = 7 or
        interpreted.phylumid = 146537
      )
      and dropped is not true and absence is not true
      and dataset_id != '72f1ab78-1fc3-493d-943f-8e16c6112f26' -- PANGAEA
    )
    group by h3;
")

df <- df %>%
  mutate(geometry = h3_to_geo_boundary_sf(h3)$geometry) %>%
  st_as_sf() %>%
  st_wrap_dateline(options = c("WRAPDATELINE=YES", "DATELINEOFFSET=180"))

world <- ne_coastline(scale = "large")

ggplot() +
  geom_sf(data = world, fill = NA, color = "red", linewidth = 0.2) +
  geom_sf(data = df, aes(fill = effort)) +
  viridis::scale_fill_viridis(trans = "log10") +
  theme_void() +
  theme(plot.title = element_text(hjust = 0.5)) +
  ggtitle("OBIS phytoplankton sampling effort (cell months, surface area corrected), H3 resolution 3")

ggsave("effort_month_h3_3.png", width = 12, height = 6, dpi = 300, scale = 1.5, bg = "white")
