#!/usr/bin/env node
/**
 * Local tv.potterhead.ir-compatible Mock Server for Debug & automated testing.
 * Generates real MP4 + HLS stream + WebVTT Persian/English subtitles + sprites.jpg/sprites.vtt using ffmpeg.
 * Usage: node scripts/mock-server.mjs [--port 5055]
 * Demo OTP code: 123456
 */
import http from 'http';
import fs from 'fs';
import path from 'path';
import { execFileSync } from 'child_process';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const portArgIdx = process.argv.indexOf('--port');
const PORT = Number(portArgIdx >= 0 ? process.argv[portArgIdx + 1] : process.env.PORT || 5055);
const DATA_DIR = path.resolve(__dirname, '../.mock-data');
const MEDIA_DIR = path.join(DATA_DIR, 'media');
const HLS_DIR = path.join(MEDIA_DIR, 'hls');
const IMG_DIR = path.join(MEDIA_DIR, 'images');
const SUB_DIR = path.join(MEDIA_DIR, 'subtitles');

for (const d of [DATA_DIR, MEDIA_DIR, HLS_DIR, IMG_DIR, SUB_DIR]) {
  fs.mkdirSync(d, { recursive: true });
}

// Generate real media assets once using ffmpeg (if not already present)
const SAMPLE_MP4 = path.join(MEDIA_DIR, 'sample-hp.mp4');
const SAMPLE_M3U8 = path.join(HLS_DIR, 'master.m3u8');
const POSTER_JPG = path.join(IMG_DIR, 'poster-series.jpg');
const BACKDROP_JPG = path.join(IMG_DIR, 'backdrop-series.jpg');
const MOVIE_POSTER_JPG = path.join(IMG_DIR, 'poster-movie.jpg');
const SPRITE_JPG = path.join(HLS_DIR, 'sprites.jpg');
const SPRITE_VTT = path.join(HLS_DIR, 'sprites.vtt');
const SUB_FA = path.join(SUB_DIR, 'ep1-fa.vtt');
const SUB_EN = path.join(SUB_DIR, 'ep1-en.vtt');

function ensureAssets() {
  if (!fs.existsSync(SAMPLE_MP4)) {
    // 16s playable 720p H.264/AAC cinematic obsidian+gold color video (~2.2MB)
    execFileSync('ffmpeg', [
      '-y', '-loglevel', 'error',
      '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=24:duration=16',
      '-f', 'lavfi', '-i', 'sine=frequency=440:duration=16',
      '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-b:v', '1100k',
      '-c:a', 'aac', '-b:a', '128k',
      '-movflags', '+faststart',
      SAMPLE_MP4,
    ]);
  }
  if (!fs.existsSync(SAMPLE_M3U8)) {
    execFileSync('ffmpeg', [
      '-y', '-loglevel', 'error',
      '-i', SAMPLE_MP4,
      '-c', 'copy',
      '-hls_time', '4',
      '-hls_playlist_type', 'vod',
      '-hls_segment_filename', path.join(HLS_DIR, 'seg_%03d.ts'),
      path.join(HLS_DIR, 'stream_720p.m3u8'),
    ]);
    fs.writeFileSync(
      SAMPLE_M3U8,
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=1280x720\nstream_720p.m3u8\n',
      'utf8'
    );
  }
  if (!fs.existsSync(POSTER_JPG)) {
    execFileSync('ffmpeg', [
      '-y', '-loglevel', 'error',
      '-f', 'lavfi', '-i', 'color=c=0x14161e:s=400x600:d=1',
      '-vf', 'drawbox=x=24:y=24:w=352:h=552:color=0xd4a84b@0.75:t=6',
      '-frames:v', '1', POSTER_JPG,
    ]);
  }
  if (!fs.existsSync(MOVIE_POSTER_JPG)) {
    execFileSync('ffmpeg', [
      '-y', '-loglevel', 'error',
      '-f', 'lavfi', '-i', 'color=c=0x1e1418:s=400x600:d=1',
      '-vf', 'drawbox=x=24:y=24:w=352:h=552:color=0xd95b5b@0.75:t=6',
      '-frames:v', '1', MOVIE_POSTER_JPG,
    ]);
  }
  if (!fs.existsSync(BACKDROP_JPG)) {
    execFileSync('ffmpeg', [
      '-y', '-loglevel', 'error',
      '-f', 'lavfi', '-i', 'color=c=0x0b0c10:s=1280x720:d=1',
      '-vf', 'drawbox=x=0:y=0:w=1280:h=720:color=0xd4a84b@0.22:t=12',
      '-frames:v', '1', BACKDROP_JPG,
    ]);
  }
  if (!fs.existsSync(SPRITE_JPG)) {
    execFileSync('ffmpeg', [
      '-y', '-loglevel', 'error',
      '-i', SAMPLE_MP4,
      '-vf', 'fps=1/4,scale=160:90,tile=4x1',
      '-frames:v', '1', SPRITE_JPG,
    ]);
    fs.writeFileSync(
      SPRITE_VTT,
      [
        'WEBVTT',
        '',
        '00:00:00.000 --> 00:00:04.000',
        'sprites.jpg#xywh=0,0,160,90',
        '',
        '00:00:04.000 --> 00:00:08.000',
        'sprites.jpg#xywh=160,0,160,90',
        '',
        '00:00:08.000 --> 00:00:12.000',
        'sprites.jpg#xywh=320,0,160,90',
        '',
        '00:00:12.000 --> 00:00:16.000',
        'sprites.jpg#xywh=480,0,160,90',
        '',
      ].join('\n'),
      'utf8'
    );
  }
  if (!fs.existsSync(SUB_FA)) {
    fs.writeFileSync(
      SUB_FA,
      [
        'WEBVTT',
        '',
        '00:00:00.500 --> 00:00:05.000',
        'به مدرسه علوم و فنون جادوگری هاگوارتز خوش آمدید.',
        '',
        '00:00:05.500 --> 00:00:10.500',
        'چوبدستی خود را آماده کنید؛ جادو آغاز شده است.',
        '',
        '00:00:11.000 --> 00:00:15.500',
        'گروه گریفیندور همیشه شجاع می‌ماند.',
        '',
      ].join('\n'),
      'utf8'
    );
  }
  if (!fs.existsSync(SUB_EN)) {
    fs.writeFileSync(
      SUB_EN,
      [
        'WEBVTT',
        '',
        '00:00:00.500 --> 00:00:05.000',
        'Welcome to Hogwarts School of Witchcraft and Wizardry.',
        '',
        '00:00:05.500 --> 00:00:10.500',
        'Raise your wand and cast Patronus!',
        '',
        '00:00:11.000 --> 00:00:15.500',
        'Gryffindor stands brave in the dark.',
        '',
      ].join('\n'),
      'utf8'
    );
  }
}

ensureAssets();

const sampleSize = fs.statSync(SAMPLE_MP4).size;
let user = {
  id: 'user-demo-1',
  phoneNumber: '09123456789',
  displayName: 'هری جادوگر',
  house: 'gryffindor',
  smsNotifyEpisodes: true,
  authSource: 'tv_otp',
};
const VALID_TOKEN = 'mock-jwt-potterhead-player-token';
const savedWatchlist = new Set(['title-hp-series']);
const progressMap = new Map();
const comments = [
  {
    _id: 'c1',
    episodeId: 'ep-hp-s01e01',
    displayName: 'هرمیون',
    house: 'gryffindor',
    body: 'صحنه ورود به تالار بزرگ فوق‌العاده بازسازی شده بود!',
    timestampSec: 4,
    isSpoiler: false,
    status: 'approved',
    likesCount: 12,
    createdAt: new Date().toISOString(),
  },
];
let ratingSummary = { average: 9.2, count: 14, byHouse: { gryffindor: { average: 9.5, count: 7 }, slytherin: { average: 8.8, count: 7 } } };

const TITLES = [
  {
    _id: 'title-hp-series',
    slug: 'harry-potter-series',
    type: 'series',
    titleFa: 'سریال هری پاتر',
    titleEn: 'Harry Potter (TV Series)',
    synopsisFa: 'اقتباس جدید و وفادارانه به هفت کتاب جی.کی. رولینگ، ساخته شده برای نسل تازه جادوگران و طرفداران قدیمی.',
    releaseYear: 2026,
    status: 'airing',
    network: 'HBO',
    isFeatured: true,
    posterLocal: '/media-images/poster-series.jpg',
    backdropLocal: '/media-images/backdrop-series.jpg',
    ratingSummary: { average: 9.2, count: 14 },
  },
  {
    _id: 'title-hp-1',
    slug: 'harry-potter-philosophers-stone',
    type: 'movie',
    titleFa: 'هری پاتر و سنگ جادو',
    titleEn: "Harry Potter and the Philosopher's Stone",
    synopsisFa: 'آغاز سفر جادویی هری پاتر در یازده‌سالگی و کشف راز سکوی نه و سه‌چهارم.',
    releaseYear: 2001,
    status: 'released',
    posterLocal: '/media-images/poster-movie.jpg',
    backdropLocal: '/media-images/backdrop-series.jpg',
    ratingSummary: { average: 8.9, count: 42 },
  },
];

const EPISODE_1 = {
  _id: 'ep-hp-s01e01',
  slug: 'hp-s01e01',
  seasonNumber: 1,
  episodeNumber: 1,
  titleFa: 'پسری که زنده ماند',
  titleEn: 'The Boy Who Lived',
  synopsisFa: 'نامه‌های هاگوارتز به خیابان پریوت می‌رسند و دنیای هری برای همیشه عوض می‌شود.',
  runtimeSec: 16,
  stillLocal: '/media-images/backdrop-series.jpg',
  publishStatus: 'published',
  hasStream: true,
  has4kHdr: false,
  hasDualAudio: true,
  markers: { introStart: 2, introEnd: 6, creditsStart: 12, creditsEnd: 15 },
  ratingSummary,
};

const MOVIE_1 = {
  _id: 'ep-hp-movie-1',
  slug: 'hp-philosophers-stone-movie',
  seasonNumber: 0,
  episodeNumber: 1,
  titleFa: 'هری پاتر و سنگ جادو (نسخه کامل)',
  titleEn: "Harry Potter and the Philosopher's Stone",
  synopsisFa: 'فیلم سینمایی کامل با پشتیبانی از رد کردن تیتراژ آغازین و پایانی.',
  runtimeSec: 16,
  stillLocal: '/media-images/backdrop-series.jpg',
  publishStatus: 'published',
  hasStream: true,
  has4kHdr: false,
  hasDualAudio: true,
  markers: { introStart: 1, introEnd: 5, creditsStart: 11, creditsEnd: 14.5 },
  ratingSummary: { average: 8.9, count: 42 },
};

const GLOSSARY = {
  hogwarts: { fa: 'هاگوارتز', note: 'مدرسه علوم و فنون جادوگری در اسکاتلند.' },
  wand: { fa: 'چوبدستی', note: 'ابزار هدایت جادو؛ چوبدستی جادوگر خود را انتخاب می‌کند.' },
  patronus: { fa: 'پاترونوس (سپر روح)', note: 'تجسم انرژی مثبت برای دفع دیوانه‌سازها.' },
  gryffindor: { fa: 'گریفیندور', note: 'یکی از چهار گروه هاگوارتز؛ نماد شجاعت.' },
};

function sendJson(res, status, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

function readJson(req) {
  return new Promise((resolve) => {
    let raw = '';
    req.on('data', (c) => { raw += c; });
    req.on('end', () => {
      try { resolve(JSON.parse(raw || '{}')); } catch { resolve({}); }
    });
  });
}

function serveFileWithRange(req, res, filePath, contentType) {
  const stat = fs.statSync(filePath);
  const range = req.headers.range;
  if (range) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(range);
    if (!match) {
      res.writeHead(416);
      res.end();
      return;
    }
    const start = match[1] ? Number(match[1]) : 0;
    const end = match[2] ? Math.min(stat.size - 1, Number(match[2])) : stat.size - 1;
    res.writeHead(206, {
      'Content-Type': contentType,
      'Accept-Ranges': 'bytes',
      'Content-Range': `bytes ${start}-${end}/${stat.size}`,
      'Content-Length': end - start + 1,
    });
    fs.createReadStream(filePath, { start, end }).pipe(res);
    return;
  }
  res.writeHead(200, {
    'Content-Type': contentType,
    'Accept-Ranges': 'bytes',
    'Content-Length': stat.size,
  });
  fs.createReadStream(filePath).pipe(res);
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://127.0.0.1:${PORT}`);
  const p = url.pathname;
  const isAuthed = req.headers.authorization === `Bearer ${VALID_TOKEN}`;

  if (p === '/api/health') return sendJson(res, 200, { success: true, service: 'potterhead-tv-mock' });

  if (p === '/api/auth/request-otp' && req.method === 'POST') {
    const body = await readJson(req);
    return sendJson(res, 200, {
      success: true,
      phoneNumber: body.phoneNumber || '09123456789',
      validityMinutes: 5,
      message: 'کد تایید آزمایشی: 123456',
    });
  }

  if (p === '/api/auth/verify-otp' && req.method === 'POST') {
    const body = await readJson(req);
    if (String(body.code) !== '123456') {
      return sendJson(res, 400, { success: false, message: 'کد تایید آزمایشی باید 123456 باشد.' });
    }
    if (body.displayName) user.displayName = body.displayName;
    if (body.phoneNumber) user.phoneNumber = body.phoneNumber;
    return sendJson(res, 200, { success: true, token: VALID_TOKEN, user });
  }

  if (p === '/api/me' && req.method === 'GET') {
    if (!isAuthed) return sendJson(res, 401, { success: false, message: 'نشست منقضی است.' });
    return sendJson(res, 200, { success: true, user });
  }

  if (p === '/api/me' && req.method === 'PUT') {
    if (!isAuthed) return sendJson(res, 401, { success: false, message: 'نشست منقضی است.' });
    const body = await readJson(req);
    if (body.displayName) user.displayName = body.displayName;
    if (body.house) user.house = body.house;
    if (typeof body.smsNotifyEpisodes === 'boolean') user.smsNotifyEpisodes = body.smsNotifyEpisodes;
    return sendJson(res, 200, { success: true, user });
  }

  if (p === '/api/home') {
    return sendJson(res, 200, {
      success: true,
      hero: TITLES[0],
      featured: [TITLES[0]],
      series: [TITLES[0]],
      movies: [TITLES[1]],
      extras: [],
      latestEpisodes: [{ ...EPISODE_1, title: TITLES[0] }],
    });
  }

  if (p === '/api/titles') {
    const t = url.searchParams.get('type');
    return sendJson(res, 200, { success: true, items: t ? TITLES.filter((x) => x.type === t) : TITLES });
  }

  if (p.startsWith('/api/titles/')) {
    const slug = p.split('/').pop();
    const title = TITLES.find((t) => t.slug === slug) || TITLES[0];
    const isMovie = title.type === 'movie';
    return sendJson(res, 200, {
      success: true,
      title,
      seasons: isMovie ? [] : [{ _id: 's1', seasonNumber: 1, nameFa: 'فصل اول: سنگ جادو' }],
      episodes: [isMovie ? MOVIE_1 : EPISODE_1],
      cast: [
        {
          _id: 'cr1',
          creditType: 'cast',
          roleFa: 'هری پاتر',
          personId: { _id: 'p1', slug: 'daniel', nameFa: 'دنیل ردکلیف', nameEn: 'Daniel Radcliffe' },
          characterId: { _id: 'ch1', slug: 'harry-potter', nameFa: 'هری پاتر', house: 'gryffindor' },
        },
      ],
      crew: [],
    });
  }

  if (p.startsWith('/api/episodes/') && p.endsWith('/watch')) {
    const slug = p.split('/')[3];
    const isMovie = slug === MOVIE_1.slug;
    const activeEp = isMovie ? MOVIE_1 : { ...EPISODE_1, slug };
    const activeTitle = isMovie ? TITLES[1] : TITLES[0];
    return sendJson(res, 200, {
      success: true,
      title: activeTitle,
      episode: activeEp,
      stream: {
        assetId: 'asset-1',
        compatUrl: '/hls/master.m3u8?md5=mock&expires=4102444800',
        hevcHdrUrl: '',
        expiresAt: 4102444800,
        spriteVttUrl: '/hls/sprites.vtt',
        spriteImageUrl: '/hls/sprites.jpg',
        probeSummary: { durationSec: 16, width: 1280, height: 720, videoCodec: 'h264', isHdr: false },
        renditions: [{ label: '720p', width: 1280, height: 720, codec: 'avc1', dynamicRange: 'SDR', bitrateKbps: 1100 }],
        audioTracks: [{ lang: 'en', labelFa: 'انگلیسی اصلی', channels: 2, codec: 'aac', isDefault: true }],
      },
      downloads: [
        {
          id: 'dl-mp4-720p',
          labelFa: 'دانلود مستقیم 720p (MP4)',
          quality: '720p',
          codec: 'H.264',
          dynamicRange: 'SDR',
          audioLabelFa: 'انگلیسی اصلی',
          sizeBytes: sampleSize,
          container: 'mp4',
          downloadUrl: '/dl/sample-hp.mp4?md5=mock&expires=4102444800',
          expiresAt: 4102444800,
        },
      ],
      subtitles: [
        { _id: 'sub-fa', lang: 'fa', labelFa: 'فارسی اختصاصی', format: 'vtt', url: '/subtitles/ep1-fa.vtt', isDefault: true },
        { _id: 'sub-en', lang: 'en', labelFa: 'انگلیسی (تعاملی)', format: 'vtt', url: '/subtitles/ep1-en.vtt', isDefault: false },
      ],
      cast: [
        {
          _id: 'cr1',
          creditType: 'cast',
          roleFa: 'هری پاتر',
          personId: { _id: 'p1', slug: 'daniel', nameFa: 'دنیل ردکلیف', nameEn: 'Daniel Radcliffe' },
        },
      ],
      crew: [],
      xRayEntries: [
        { _id: 'xr1', startSec: 0, endSec: 8, kind: 'location', titleFa: 'تالار بزرگ هاگوارتز', bodyFa: 'تالار بزرگ با سقف جادویی که آسمان واقعی را بازتاب می‌دهد.', spoilerLevel: 'none' },
        { _id: 'xr2', startSec: 8, endSec: 16, kind: 'spell', titleFa: 'سپر روح (Expecto Patronum)', bodyFa: 'یکی از پیچیده‌ترین وردهای دفاع در برابر جادوی سیاه.', spoilerLevel: 'none' },
      ],
      seasonEpisodes: [EPISODE_1],
      prevEpisode: null,
      nextEpisode: null,
      progress: progressMap.get(EPISODE_1._id) || null,
    });
  }

  if (p.includes('/downloads/') && p.endsWith('/link')) {
    return sendJson(res, 200, {
      success: true,
      downloadUrl: '/dl/sample-hp.mp4?md5=mock&expires=4102444800',
      expiresAt: 4102444800,
    });
  }

  if (p === '/api/glossary/lookup') {
    const word = String(url.searchParams.get('word') || '').toLowerCase();
    const hit = GLOSSARY[word];
    return sendJson(res, 200, {
      success: true,
      entry: hit ? { word, found: true, ...hit } : { word, found: false, fa: '', note: '' },
    });
  }

  if (p === '/api/search') {
    const q = String(url.searchParams.get('q') || '').toLowerCase();
    return sendJson(res, 200, {
      success: true,
      query: q,
      titles: TITLES.filter((t) => `${t.titleFa} ${t.titleEn}`.toLowerCase().includes(q)),
      episodes: `${EPISODE_1.titleFa} ${EPISODE_1.titleEn}`.toLowerCase().includes(q) ? [{ ...EPISODE_1, title: TITLES[0] }] : [],
      people: [],
      characters: [],
    });
  }

  if (p === '/api/me/progress' && req.method === 'GET') {
    if (!isAuthed) return sendJson(res, 401, { success: false, message: 'unauthorized' });
    const items = Array.from(progressMap.entries()).map(([epId, prog]) => ({
      _id: `prog-${epId}`,
      episodeId: EPISODE_1,
      titleId: TITLES[0],
      positionSec: prog.positionSec,
      durationSec: prog.durationSec,
      completed: prog.completed,
      lastWatchedAt: new Date().toISOString(),
    }));
    return sendJson(res, 200, { success: true, items });
  }

  if (p === '/api/me/progress' && req.method === 'POST') {
    if (!isAuthed) return sendJson(res, 401, { success: false, message: 'unauthorized' });
    const body = await readJson(req);
    progressMap.set(body.episodeId, {
      positionSec: Number(body.positionSec) || 0,
      durationSec: Number(body.durationSec) || 16,
      completed: (Number(body.positionSec) || 0) / Math.max(1, Number(body.durationSec) || 16) >= 0.9,
    });
    return sendJson(res, 200, { success: true });
  }

  if (p === '/api/me/watchlist') {
    if (!isAuthed) return sendJson(res, 401, { success: false, message: 'unauthorized' });
    const items = Array.from(savedWatchlist).map((id) => ({ _id: `wl-${id}`, titleId: TITLES.find((t) => t._id === id) }));
    return sendJson(res, 200, { success: true, items });
  }

  if (p.startsWith('/api/me/watchlist/check/')) {
    const id = p.split('/').pop();
    return sendJson(res, 200, { success: true, saved: savedWatchlist.has(id) });
  }

  if (p === '/api/me/watchlist/toggle' && req.method === 'POST') {
    const body = await readJson(req);
    if (savedWatchlist.has(body.titleId)) savedWatchlist.delete(body.titleId);
    else savedWatchlist.add(body.titleId);
    return sendJson(res, 200, { success: true, saved: savedWatchlist.has(body.titleId) });
  }

  if (p.includes('/comments') && req.method === 'GET') {
    return sendJson(res, 200, {
      success: true,
      items: comments,
      timelineMarkers: comments.filter((c) => typeof c.timestampSec === 'number').map((c) => ({
        _id: c._id,
        displayName: c.displayName,
        house: c.house,
        timestampSec: c.timestampSec,
        isSpoiler: c.isSpoiler,
        excerpt: c.body.slice(0, 80),
      })),
    });
  }

  if (p.includes('/comments') && req.method === 'POST') {
    if (!isAuthed) return sendJson(res, 401, { success: false, message: 'unauthorized' });
    const body = await readJson(req);
    const created = {
      _id: `c-${Date.now()}`,
      episodeId: EPISODE_1._id,
      displayName: user.displayName,
      house: user.house,
      body: body.body,
      timestampSec: body.timestampSec ?? null,
      isSpoiler: Boolean(body.isSpoiler),
      status: 'approved',
      likesCount: 0,
      createdAt: new Date().toISOString(),
    };
    comments.unshift(created);
    return sendJson(res, 201, { success: true, status: 'approved', message: 'دیدگاه منتشر شد.', comment: created });
  }

  if (p.endsWith('/like') && req.method === 'POST') {
    return sendJson(res, 200, { success: true, liked: true, likesCount: 13 });
  }

  if (p.endsWith('/report') && req.method === 'POST') {
    return sendJson(res, 200, { success: true, message: 'گزارش ثبت شد.' });
  }

  if (p.endsWith('/rating') && req.method === 'POST') {
    const body = await readJson(req);
    ratingSummary = { ...ratingSummary, count: ratingSummary.count + 1 };
    return sendJson(res, 200, { success: true, score: body.score, ratingSummary });
  }

  // Static media serving
  if (p.startsWith('/dl/')) {
    return serveFileWithRange(req, res, SAMPLE_MP4, 'video/mp4');
  }
  if (p.startsWith('/hls/')) {
    const file = path.join(HLS_DIR, path.basename(p));
    if (fs.existsSync(file)) {
      const ext = path.extname(file);
      const mime = ext === '.m3u8' ? 'application/vnd.apple.mpegurl' : ext === '.ts' ? 'video/mp2t' : ext === '.vtt' ? 'text/vtt; charset=utf-8' : 'image/jpeg';
      return serveFileWithRange(req, res, file, mime);
    }
  }
  if (p.startsWith('/media-images/')) {
    const file = path.join(IMG_DIR, path.basename(p));
    if (fs.existsSync(file)) return serveFileWithRange(req, res, file, 'image/jpeg');
  }
  if (p.startsWith('/subtitles/')) {
    const file = path.join(SUB_DIR, path.basename(p));
    if (fs.existsSync(file)) return serveFileWithRange(req, res, file, 'text/vtt; charset=utf-8');
  }

  res.writeHead(404);
  res.end('Not Found');
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`Potterhead TV Mock Server listening on http://127.0.0.1:${PORT} (demo OTP: 123456)`);
});
