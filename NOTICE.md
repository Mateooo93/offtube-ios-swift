OffTube for iPhone uses the OffTube desktop icon set, palette and library conventions.
The private sideload build includes the following runtime components.

* CPython and its standard library via BeeWare Python-Apple-support 3.13-b20
  (https://github.com/beeware/Python-Apple-support). The Python license is included
  at python/lib/python3.13/LICENSE.txt. This build also includes the runtime's
  bundled OpenSSL, bzip2, libffi, XZ and mpdecimal libraries.
* yt-dlp (https://github.com/yt-dlp/yt-dlp) and the bundled yt-dlp-ejs package
  from the desktop Python zipapp. See the upstream projects for licensing and
  third-party notices.
* certifi (https://github.com/certifi/python-certifi). Its license is included
  at app/certifi/LICENSE.
