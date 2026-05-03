FROM postgres:16-alpine

# 1. Copy the dictionary files
COPY bg_BG.dict /usr/share/postgresql/$PG_MAJOR/tsearch_data/
COPY bg_BG.affix /usr/share/postgresql/$PG_MAJOR/tsearch_data/
COPY bulgarian.stop /usr/share/postgresql/$PG_MAJOR/tsearch_data/

# 2. Copy an initialization script to run the SQL commands automatically
# Make sure this file exists in your local directory!
COPY init-bulgarian-fts.sql /docker-entrypoint-initdb.d/
