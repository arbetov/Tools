# YoutubeLoad

Downloads audio from YouTube as MP3 and splits it into parts by silence. Windows only.

Requires [yt-dlp](https://github.com/yt-dlp/yt-dlp), [ffmpeg](https://ffmpeg.org) (with ffprobe) and, for full YouTube support, [Deno](https://deno.com) in `PATH`.

1. Create `links.txt` next to the scripts, one YouTube link per line.
2. Run `YoutubeLoad.silence.bat`.

Each video is saved as `title.mp3`, and its parts as `title\01 - title.mp3`, `title\02 - title.mp3` and so on. If no suitable pause is found, only the whole file is kept. If the parts folder already exists, the video is not split again.

The save folder, silence threshold, pause length and minimum part length are set at the top of `YoutubeLoad.silence.bat`.

To choose settings, drag an MP3 onto `FindPauses.bat`. It shows how many parts different thresholds and pause lengths would give, without cutting anything. Then edit the settings, delete the old parts folder and run `YoutubeLoad.silence.bat` again. The MP3 is not downloaded again.
