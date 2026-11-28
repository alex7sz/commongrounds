-- Outline of city/neighborhood communities: simplified GeoJSON Polygon/MultiPolygon (OpenStreetMap, ODbL).
-- NULL = no outline (interest communities, pin fallback, seeded communities that use the app's hard-coded outline).
ALTER TABLE communities ADD COLUMN boundary jsonb;
