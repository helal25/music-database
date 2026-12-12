-- 1. Insert parent records before child records
INSERT INTO genres (genre_name)
VALUES ('Progressive Rock');

INSERT INTO labels (label_name, origin)
VALUES ('Harvest Records', 'United Kingdom');

INSERT INTO artists (artist_name, birth_date, birthplace)
VALUES ('Pink Floyd', '1965-01-01', 'London, United Kingdom');

INSERT INTO releases (release_name, artist_id, label_id, release_type)
VALUES ('The Dark Side of the Moon', 1, 1, 'album');

INSERT INTO songs (song_name, release_id, track_id, duration)
VALUES
    ('Time', 1, 4, '00:06:53'),
    ('Money', 1, 6, '00:06:22');

INSERT INTO song_genres (song_id, genre_id)
VALUES
    (1, 1),
    (2, 1);

INSERT INTO playlists (playlist_name, created_at)
VALUES ('Chill Vibes', NOW());

INSERT INTO playlist_songs (playlist_id, order_number, song_id, added_at)
VALUES
    (1, 1, 1, NOW()),
    (1, 2, 2, NOW());

-- 2. Refresh materialized views so queries reflect the newly inserted rows
REFRESH MATERIALIZED VIEW CONCURRENTLY release_stats;
REFRESH MATERIALIZED VIEW CONCURRENTLY playlist_view;

-- 3. Retrieve stats for a specific release
SELECT *
FROM release_stats
WHERE release_name = 'The Dark Side of the Moon';

-- Retrieve stats for a specific playlist
SELECT *
FROM playlist_view
WHERE playlist_name = 'Chill Vibes';

-- Retrieve stats for a specifc song
SELECT *
FROM release_stats
WHERE release_id IN (
    SELECT release_id
    FROM songs
    WHERE song_name = 'Money'
);

-- Retrieves songs for a specifc genre
SELECT *
FROM release_stats
WHERE genre_ids @> ARRAY[1];