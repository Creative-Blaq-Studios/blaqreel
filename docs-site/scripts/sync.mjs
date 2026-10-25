// Copies the repository's Markdown into the site, so each fact is written
// once: the guides in docs/, the skill's files, the install guide and the
// changelog stay where they are, and the site renders them. Links between
// them become links between pages; links to anything else go to the file
// on GitHub; docs/media/ is served at media/. Runs before `dev` and
// `build`; the pages it writes are not committed.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const site = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const repo = path.resolve(site, '..');
const content = path.join(site, 'src/content/docs');
const github = 'https://github.com/Creative-Blaq-Studios/blaqreel/blob/main';

/** Each source, by its path in the repository, and the page it becomes. */
export const pages = {
  'docs/guide/quick-start.md': { slug: 'start/quick-start' },
  'docs/guide/how-it-works.md': { slug: 'start/how-it-works' },
  'docs/guide/making-a-film.md': { slug: 'start/making-a-film' },
  'docs/guide/setup.md': { slug: 'start/setup' },
  'INSTALL.md': { slug: 'start/install', title: 'Install with an agent' },
  'skill/blaq-reel/TECHNIQUES.md': { slug: 'films/choosing-techniques', title: 'Choosing techniques' },
  'skill/blaq-reel/MOTION.md': { slug: 'films/motion', title: 'How a film moves' },
  'docs/scene-script.md': { slug: 'reference/scene-script' },
  'docs/guide/command-line.md': { slug: 'reference/command-line' },
  'skill/blaq-reel/reference.md': { slug: 'reference/facts', title: 'Commands and formats' },
  'skill/blaq-reel/SKILL.md': { slug: 'reference/skill', title: 'The agent skill' },
  'docs/guide/troubleshooting.md': { slug: 'reference/troubleshooting' },
  'docs/guide/narrated.md': { slug: 'json/narrated' },
  'docs/narration.md': { slug: 'json/narration', title: 'Narration reference' },
  'docs/looks.md': { slug: 'json/looks' },
  'docs/contributing-looks.md': { slug: 'json/contributing-looks', title: 'Adding a look' },
  'docs/guide/studio.md': { slug: 'json/studio' },
  'docs/guide/specs.md': { slug: 'json/specs' },
  'docs/guide/packs.md': { slug: 'json/packs' },
  'docs/guide/developing.md': { slug: 'project/developing' },
  'blaq_reel/CHANGELOG.md': { slug: 'project/changelog', title: 'Changelog' },
};

// Pages written by hand in the site, by the repository path a link may use.
const handwritten = { 'docs-site/techniques': 'techniques', 'docs-site/examples': 'examples' };

const route = (slug) => `/${slug}/`;

/** [to] as a link from the page at [from], both routes. */
function relative(from, to) {
  const rel = path.posix.relative(from, to.endsWith('/') ? to : path.posix.dirname(to));
  if (to.endsWith('/')) return rel === '' ? './' : `${rel}/`;
  return `${rel === '' ? '.' : rel}/${path.posix.basename(to)}`;
}

/** Where a link written in [source] (a repository path) should go. */
function target(href, source, from) {
  if (/^([a-z]+:|#|\/\/)/i.test(href)) return href;
  const [file, hash] = href.split('#');
  if (file === '') return href;
  const inRepo = path.posix.normalize(path.posix.join(path.posix.dirname(source), file));
  const anchor = hash ? `#${hash}` : '';
  const page = pages[inRepo] ?? (handwritten[inRepo] && { slug: handwritten[inRepo] });
  if (page) return relative(from, route(page.slug)) + anchor;
  if (inRepo.startsWith('docs/media/')) return relative(from, `/media/${inRepo.slice(11)}`);
  if (inRepo.startsWith('..')) return href;
  return `${github}/${inRepo.replace(/\/$/, '')}${anchor}`;
}

function convert(source, { slug, title }) {
  let text = fs.readFileSync(path.join(repo, source), 'utf8');
  let description;
  // The skill's own front matter is for agents; the page gets its own.
  text = text.replace(/^---\n([\s\S]*?)\n---\n/, (_, fm) => {
    description = /^description: (.*)$/m.exec(fm)?.[1];
    return '';
  });
  const h1 = /^# (.+)$/m.exec(text);
  if (h1) text = text.replace(h1[0], '');
  const from = route(slug);
  // Links and pictures, outside code.
  const parts = text.split(/(```[\s\S]*?```|`[^`\n]*`)/);
  text = parts
    .map((part, i) => {
      if (i % 2 === 1) return part;
      return part
        .replace(/(\]\()([^)\s]+)(\))/g, (_, a, href, b) => a + target(href, source, from) + b)
        .replace(/((?:src|href)=")([^"]+)(")/g, (_, a, href, b) => a + target(href, source, from) + b);
    })
    .join('');
  const name = title ?? h1?.[1] ?? path.basename(source, '.md');
  const front = [
    '---',
    `title: ${JSON.stringify(name)}`,
    ...(description ? [`description: ${JSON.stringify(description)}`] : []),
    'editUrl: ' + JSON.stringify(`https://github.com/Creative-Blaq-Studios/blaqreel/edit/main/${source}`),
    '---',
    '',
    `<!-- Made from ${source} by docs-site/scripts/sync.mjs: edit that file, not this one. -->`,
    '',
  ].join('\n');
  return front + text.replace(/^\n+/, '');
}

export function sync() {
  for (const dir of new Set(Object.values(pages).map((p) => p.slug.split('/')[0]))) {
    fs.rmSync(path.join(content, dir), { recursive: true, force: true });
  }
  for (const [source, page] of Object.entries(pages)) {
    const out = path.join(content, `${page.slug}.md`);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    fs.writeFileSync(out, convert(source, page));
  }
  const media = path.join(site, 'public/media');
  fs.rmSync(media, { recursive: true, force: true });
  fs.cpSync(path.join(repo, 'docs/media'), media, { recursive: true });
  console.log(`sync: ${Object.keys(pages).length} pages and docs/media`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) sync();
