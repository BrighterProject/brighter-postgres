CREATE TEXT SEARCH DICTIONARY bulgarian_ispell (
    TEMPLATE = ispell,
    DictFile = bg_BG,
    AffFile = bg_BG,
    StopWords = bulgarian
);

CREATE TEXT SEARCH CONFIGURATION bulgarian (COPY = simple);

ALTER TEXT SEARCH CONFIGURATION bulgarian
    ALTER MAPPING FOR asciiword, asciihword, hword_asciipart, word, hword, hword_part
    WITH bulgarian_ispell, simple;
