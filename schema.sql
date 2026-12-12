-- Represents different release types
CREATE TYPE release_types AS ENUM ('single', 'album', 'EP', 'LP');

-- Central normalized lookup table for musical genres
CREATE TABLE genres (
    id SERIAL PRIMARY KEY,
    genre_name VARCHAR(50) NOT NULL UNIQUE
);

-- Commercial record labels
CREATE TABLE labels (
    id SERIAL PRIMARY KEY,
    label_name VARCHAR(255) NOT NULL,
    origin VARCHAR(255)
);

-- Musical acts and solo artists 
CREATE TABLE artists (
    id SERIAL PRIMARY KEY,
    artist_name VARCHAR(255) NOT NULL,
    birth_date DATE,
    birthplace VARCHAR(255)
);

-- Releases (albums, EPs, singles, LPs)
CREATE TABLE releases (
    id SERIAL PRIMARY KEY,
    release_name VARCHAR(255) NOT NULL,
    artist_id INT NOT NULL REFERENCES artists (id),
    label_id INT REFERENCES labels (id),
    release_type release_types NOT NULL
);

-- Individual tracks 
CREATE TABLE songs (
    id SERIAL PRIMARY KEY,
    song_name VARCHAR(255) NOT NULL,
    release_id INT NOT NULL REFERENCES releases (id),
    track_id INT NOT NULL,
    duration INTERVAL NOT NULL DEFAULT INTERVAL '0 seconds',
    UNIQUE (release_id, track_id)
);

-- User-curated playlists
CREATE TABLE playlists (
    id SERIAL PRIMARY KEY,
    playlist_name VARCHAR(255) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ordered many-to-many mapping between playlists and songs
CREATE TABLE playlist_songs (
    id SERIAL PRIMARY KEY,
    playlist_id INT NOT NULL REFERENCES playlists (id) ON DELETE CASCADE,
    order_number INT NOT NULL,
    song_id INT NOT NULL REFERENCES songs (id),
    added_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (playlist_id, song_id),
    UNIQUE (playlist_id, order_number)
);

-- Many-to-many genre junction tables
CREATE TABLE song_genres (
    song_id INT NOT NULL REFERENCES songs (id) ON DELETE CASCADE,
    genre_id INT NOT NULL REFERENCES genres (id) ON DELETE RESTRICT,
    PRIMARY KEY (song_id, genre_id)
);

CREATE TABLE label_genres (
    label_id INT NOT NULL REFERENCES labels (id) ON DELETE CASCADE,
    genre_id INT NOT NULL REFERENCES genres (id) ON DELETE RESTRICT,
    PRIMARY KEY (label_id, genre_id)
);

CREATE TABLE artist_genres (
    artist_id INT NOT NULL REFERENCES artists (id) ON DELETE CASCADE,
    genre_id INT NOT NULL REFERENCES genres (id) ON DELETE RESTRICT,
    PRIMARY KEY (artist_id, genre_id)
);

-- B-tree indexes on foreign keys
CREATE INDEX idx_songs_release_id ON songs (release_id);
CREATE INDEX idx_releases_artist_id ON releases (artist_id);
CREATE INDEX idx_releases_label_id ON releases (label_id);
CREATE INDEX idx_playlist_songs_playlist_id ON playlist_songs (playlist_id);
CREATE INDEX idx_playlist_songs_song_id ON playlist_songs (song_id);

-- Reverse B-tree indexes on genre_id for discovery queries
CREATE INDEX idx_song_genres_genre_id ON song_genres (genre_id);
CREATE INDEX idx_label_genres_genre_id ON label_genres (genre_id);
CREATE INDEX idx_artist_genres_genre_id ON artist_genres (genre_id);

-- Playlist summary
CREATE MATERIALIZED VIEW playlist_view AS
WITH playlist_durations AS (
    SELECT
        p.id AS playlist_id,
        p.playlist_name,
        p.created_at,
        COALESCE(SUM(s.duration), INTERVAL '0 seconds') AS total_duration,
        COUNT(s.id) AS total_songs
    FROM playlists p
    LEFT JOIN playlist_songs ps ON p.id = ps.playlist_id
    LEFT JOIN songs s ON s.id = ps.song_id
    GROUP BY p.id, p.playlist_name, p.created_at
),
playlist_genres AS (
    SELECT
        ps.playlist_id,
        ARRAY_REMOVE(ARRAY_AGG(DISTINCT sg.genre_id), NULL) AS genre_ids
    FROM playlist_songs ps
    LEFT JOIN song_genres sg ON ps.song_id = sg.song_id
    GROUP BY ps.playlist_id
)
SELECT
    pd.playlist_id,
    pd.playlist_name,
    pd.created_at,
    pd.total_duration,
    pd.total_songs,
    COALESCE(pg.genre_ids, ARRAY[]::INT[]) AS genre_ids
FROM playlist_durations pd
LEFT JOIN playlist_genres pg ON pd.playlist_id = pg.playlist_id;

-- Release summary
CREATE MATERIALIZED VIEW release_stats AS
WITH release_durations AS (
    SELECT
        r.id AS release_id,
        r.release_name,
        r.artist_id,
        r.label_id,
        r.release_type,
        COALESCE(SUM(s.duration), INTERVAL '0 seconds') AS total_duration,
        COUNT(s.id) AS count_of_songs
    FROM releases r
    LEFT JOIN songs s ON r.id = s.release_id
    GROUP BY r.id, r.release_name, r.artist_id, r.label_id, r.release_type
),
release_genres AS (
    SELECT
        s.release_id,
        ARRAY_REMOVE(ARRAY_AGG(DISTINCT sg.genre_id), NULL) AS genre_ids
    FROM songs s
    LEFT JOIN song_genres sg ON s.id = sg.song_id
    GROUP BY s.release_id
)
SELECT
    rd.release_id,
    rd.release_name,
    rd.artist_id,
    rd.label_id,
    rd.release_type,
    rd.total_duration,
    rd.count_of_songs,
    COALESCE(rg.genre_ids, ARRAY[]::INT[]) AS genre_ids
FROM release_durations rd
LEFT JOIN release_genres rg ON rd.release_id = rg.release_id;

-- Unique indexes (required for REFRESH MATERIALIZED VIEW CONCURRENTLY)
CREATE UNIQUE INDEX idx_playlist_view_playlist_id ON playlist_view (playlist_id);
CREATE UNIQUE INDEX idx_release_stats_release_id ON release_stats (release_id);

-- GIN indexes for array-based genre filtering
CREATE INDEX idx_playlist_view_genres ON playlist_view USING GIN (genre_ids);
CREATE INDEX idx_release_stats_genres ON release_stats USING GIN (genre_ids);