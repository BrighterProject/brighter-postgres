-- Reconcile the `bulgarian` text-search configuration on an EXISTING cluster.
--
-- Safe to run repeatedly. Replaces the interim `COPY = simple` stopgap (created as an
-- emergency unblock) with the real ispell-backed configuration. Requires the dictionary
-- files (bg_bg.dict, bg_bg.affix, bulgarian.stop) to already be present in the server's
-- tsearch_data dir — i.e. the cluster must run the Dockerfile.cnpg image first.
--
-- The property_translations.search_vector trigger resolves `'bulgarian'::regconfig` at
-- runtime, so swapping the config definition is transparent to the trigger. Stored
-- tsvectors hold lexemes (not a config reference), so DROP does not require CASCADE.
BEGIN;

DROP TEXT SEARCH CONFIGURATION IF EXISTS bulgarian;
DROP TEXT SEARCH DICTIONARY IF EXISTS bulgarian_ispell;

CREATE TEXT SEARCH DICTIONARY bulgarian_ispell (
    TEMPLATE = ispell,
    DictFile = bg_bg,
    AffFile = bg_bg,
    StopWords = bulgarian
);

CREATE TEXT SEARCH CONFIGURATION bulgarian (COPY = simple);

ALTER TEXT SEARCH CONFIGURATION bulgarian
    ALTER MAPPING FOR asciiword, asciihword, hword_asciipart, word, hword, hword_part
    WITH bulgarian_ispell, simple;

-- Rebuild stored vectors so bg rows use the ispell lexemes. Setting the column to NULL
-- fires the BEFORE INSERT/UPDATE trigger, which recomputes from name/description/address.
UPDATE property_translations SET search_vector = NULL WHERE locale = 'bg';

COMMIT;
