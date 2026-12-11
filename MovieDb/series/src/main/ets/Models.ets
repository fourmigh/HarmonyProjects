/** 系列里的一部电影。 */
export interface SeriesMovie {
  tmdbId: number;
  title: string;
  originalTitle: string;
  year: string;
}

/** 一个电影合集（系列）。 */
export interface Series {
  tmdbId: number;
  name: string;
  movies: SeriesMovie[];
}
