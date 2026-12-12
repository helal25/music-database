# Design Document

By Mohamed Helal 
## Scope

The database for this music management system includes all entities necessary to track musical artists, record labels, music releases, individual tracks, user-curated playlists, and genre classifications. As such, included in the database's scope is:

- **Artists**, including basic biographical details and career origins
- **Record Labels**, including label branding and headquarters origin
- **Releases** (albums, EPs, singles, LPs), capturing structural metadata and publishing details
- **Songs**, including track names, track numbers, and playback durations
- **Playlists**, including user creation timestamps and ordered track sequences
- **Genres**, represented as a normalized catalog of musical genres supporting many-to-many associations across songs, artists, and record labels

Out of scope are elements like user billing/subscription models, streaming royalty calculations, lyrics text storage, audio file binary blobs, and social networking features (such as user comments or follows).

## Functional Requirements

This database will support:

- Full CRUD operations for artists, record labels, releases, songs, and playlists
- Grouping songs into releases with strict ordering via release track identifiers
- Assembling ordered playlists with arbitrary sequences of songs, allowing timestamps for track additions
- Many-to-many tagging of musical genres to songs, record labels, and artists
- Aggregating statistical snapshots (total play duration, track counts, associated genre tags) for both releases and playlists without recalculating heavy join trees on real-time reads

Note that in this iteration, a song must be published under a primary release container (such as a single or album) and releases are associated with a single primary artist. Multi-artist collaborations on single releases are planned for subsequent iterations.

## Representation

Entities are captured in PostgreSQL tables using the following schema.

### Entities

The database includes the following entities:

#### Genres

The `genres` table represents the central, normalized lookup dictionary for all musical styles:

- `id`, which specifies the unique ID for the genre as a `SERIAL`. This column has the `PRIMARY KEY` constraint applied.
- `genre_name`, which specifies the textual name of the genre as a `VARCHAR(50)`. A `NOT NULL` constraint ensures no blank entries exist, and a `UNIQUE` constraint prevents duplicate genre categories from entering the system.

#### Labels

The `labels` table represents commercial record labels:

- `id`, which specifies the unique ID for the label as a `SERIAL`. This column has the `PRIMARY KEY` constraint applied.
- `label_name`, which specifies the official commercial name of the label as a `VARCHAR(255)`. This column has a `NOT NULL` constraint applied.
- `origin`, which specifies the founding city or country of the label as a `VARCHAR(255)`. This attribute is nullable to allow records where regional origin is ambiguous or unannounced.

#### Artists

The `artists` table captures musical acts and solo musicians:

- `id`, which specifies the unique ID for the artist as a `SERIAL`. This column has the `PRIMARY KEY` constraint applied.
- `artist_name`, which specifies the artist's professional stage name or band name as a `VARCHAR(255)`. This column has a `NOT NULL` constraint applied.
- `birth_date`, which captures the birth date of a solo musician or founding date of a band as a `DATE`.
- `birthplace`, which captures the geographical origin or formation location as a `VARCHAR(255)`.

#### Releases

The `releases` table captures commercial or digital collections of songs (e.g., albums, singles):

- `id`, which specifies the unique ID for the release as a `SERIAL`. This column has the `PRIMARY KEY` constraint applied.
- `release_name`, which specifies the title of the release as a `VARCHAR(255)` with a `NOT NULL` constraint applied.
- `artist_id`, which specifies the ID of the recording artist as an `INT`. This column has a `NOT NULL` constraint and a `FOREIGN KEY` constraint referencing `id` in `artists` to guarantee referential integrity.
- `label_id`, which specifies the publishing label as an `INT`. This column has a `FOREIGN KEY` constraint referencing `id` in `labels`. It is nullable to accommodate independent, self-released records.
- `release_type`, which designates the structural format of the collection. It uses a custom PostgreSQL enum type `release_types` constrained to `'single'`, `'album'`, `'EP'`, or `'LP'`.

#### Songs

The `songs` table records individual audio recordings:

- `id`, which specifies the unique ID for the song as a `SERIAL`. This column has the `PRIMARY KEY` constraint applied.
- `song_name`, which specifies the title of the track as a `VARCHAR(255)`. A `NOT NULL` constraint is applied.
- `release_id`, which specifies the release on which the song was published as an `INT`. This column has a `NOT NULL` constraint and a `FOREIGN KEY` constraint referencing `id` in `releases`.
- `track_id`, which specifies the numerical track order on the album as an `INT` with a `NOT NULL` constraint. A composite `UNIQUE (release_id, track_id)` constraint ensures no two songs occupy the same track slot on a single release.
- `duration`, which records the track length using the native `INTERVAL` data type (e.g., `'00:03:45'`). It defaults to `'0 seconds'::INTERVAL` with a `NOT NULL` constraint to guarantee valid arithmetic when summing runtimes.

#### Playlists

The `playlists` table represents user-curated listening collections:

- `id`, which specifies the unique ID for the playlist as a `SERIAL`. This column has the `PRIMARY KEY` constraint applied.
- `playlist_name`, which specifies the title of the playlist as a `VARCHAR(255)` with a `NOT NULL` constraint applied.
- `created_at`, which stores the creation timestamp with timezone precision as a `TIMESTAMPTZ`. It defaults to `NOW()`.

#### Playlist Songs

The `playlist_songs` junction table maintains ordered, many-to-many relationships between playlists and tracks:

- `id`, which specifies the unique ID for the playlist entry as a `SERIAL` with a `PRIMARY KEY` constraint.
- `playlist_id`, which specifies the target playlist as an `INT` with a `NOT NULL` constraint and a `FOREIGN KEY` constraint referencing `id` in `playlists` with cascading deletions.
- `song_id`, which specifies the referenced track as an `INT` with a `NOT NULL` constraint and a `FOREIGN KEY` constraint referencing `id` in `songs`.
- `order_number`, which defines the explicit playback position within the playlist as an `INT` with a `NOT NULL` constraint.
- `added_at`, which captures when the track was added to the playlist as a `TIMESTAMPTZ DEFAULT NOW()`.

Two composite constraints are applied:
1. `UNIQUE (playlist_id, song_id)` prevents the accidental duplication of the exact same song within a single playlist.
2. `UNIQUE (playlist_id, order_number)` guarantees deterministic playback order by preventing slot collisions.

#### Junction Entities for Genre Classifications

To reflect real-world musical versatility without denormalizing base tables or introducing schema migrations via `ENUM` additions, three dedicated junction tables link genres to entities:

- **`song_genres`**: Maps `(song_id, genre_id)` as a composite `PRIMARY KEY`. Foreign keys reference `songs(id)` on delete cascade and `genres(id)` on delete restrict.
- **`label_genres`**: Maps `(label_id, genre_id)` as a composite `PRIMARY KEY`. Foreign keys reference `labels(id)` on delete cascade and `genres(id)` on delete restrict.
- **`artist_genres`**: Maps `(artist_id, genre_id)` as a composite `PRIMARY KEY`. Foreign keys reference `artists(id)` on delete cascade and `genres(id)` on delete restrict.

### Relationships

The entity relationship diagram describes the schema dependencies:

![ER Diagram](diagram.png)

As detailed by the schema:

- One **Artist** can create 0 to many **Releases** (an artist record may be created prior to their catalog being uploaded). Each **Release** is attributed to one and only one primary **Artist**.
- One **Label** can publish 0 to many **Releases**. A **Release** belongs to 0 or 1 **Label** (allowing for self-published, unbacked music).
- One **Release** contains 1 to many **Songs**. A **Song** belongs to one and only one **Release**.
- One **Song** can appear in 0 to many **Playlists** via `playlist_songs`. A **Playlist** can contain 0 to many **Songs**.
- **Genres** maintain many-to-many associations with **Artists**, **Labels**, and **Songs** through their respective junction tables (`artist_genres`, `label_genres`, `song_genres`). A genre can describe zero or multiple records, and a single record can be tagged under multiple styles.

## Optimizations

### Foreign Key Indexing
Foreign key lookups and relational joins are accelerated using standard B-tree indexes across all foreign keys:

- `idx_songs_release_id` on `songs (release_id)`
- `idx_releases_artist_id` on `releases (artist_id)`
- `idx_releases_label_id` on `releases (label_id)`
- `idx_playlist_songs_playlist_id` on `playlist_songs (playlist_id)`
- `idx_playlist_songs_song_id` on `playlist_songs (song_id)`
- Composite primary keys on `song_genres`, `artist_genres`, and `label_genres` inherently generate unique indexes on `(entity_id, genre_id)`, speeding lookups by entity. Secondary reverse indexes are placed on `genre_id` across these junction tables to facilitate reverse discovery (e.g., finding all songs in a given genre).

### Precomputed Views (Materialized Views)
Calculating the total runtime and distinct genres across large catalogs requires expensive multi-table joins and aggregation routines. To avoid degrading read performance on high-traffic client requests, the schema provides two precomputed materialized views:

1. **`release_stats`**: Precalculates total album duration (`total_duration`), total track counts (`count_of_songs`), and aggregates all unique associated genre IDs into a PostgreSQL array (`genre_ids`). A common table expression (CTE) isolates duration calculation from genre joins to avoid Cartesian fan-out multiplication.
2. **`playlist_view`**: Precalculates total playlist runtime (`total_duration`), total track counts (`total_songs`), and distinct genre array tags (`genre_ids`).

Both materialized views are supported by unique indexes on their primary keys (`idx_release_stats_release_id` and `idx_playlist_view_playlist_id`). This permits non-blocking, background data synchronization using:

```sql
REFRESH MATERIALIZED VIEW CONCURRENTLY release_stats;
REFRESH MATERIALIZED VIEW CONCURRENTLY playlist_view;
```

Furthermore, GIN indexes (`idx_release_stats_genres` and `idx_playlist_view_genres`) are built directly on the precomputed `genre_ids` array columns, allowing sub-millisecond filtering using array operators (e.g., `WHERE genre_ids @> ARRAY[3]`).

## Limitations

- **Single Primary Artist per Release:** Currently, releases are bound to one `artist_id`. Collaborative albums, multi-artist compilations, or releases with featured guest artists at the track level are not natively isolated without shifting to a many-to-many `release_artists` junction table.
- **Materialized View Freshness:** Because `playlist_view` and `release_stats` are materialized, duration and track count changes are not immediately visible until a refresh job executes. Real-time frontends needing immediate reflection of newly added tracks should read the underlying relational tables or query standard, non-materialized views.
- **Single Instance Tracks in Playlists:** The unique constraint `UNIQUE (playlist_id, song_id)` prevents the same track from appearing multiple times in a single playlist. Users wishing to repeat songs at different intervals within a playlist cannot do so under this constraint.
