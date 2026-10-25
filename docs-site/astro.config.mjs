import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { blaqDarkTheme } from './src/styles/blaq-dark-theme.mjs';

// Where the site is served. Links inside the pages are relative, so the
// same build works under any base.
//   DEPLOY_TARGET=github-pages  → https://creative-blaq-studios.github.io/blaqreel
//   DEPLOY_TARGET=domain        → SITE_URL, at its root
const target = process.env.DEPLOY_TARGET ?? 'github-pages';
const site =
  target === 'domain'
    ? (process.env.SITE_URL ?? 'https://blaqreel.dev')
    : 'https://creative-blaq-studios.github.io';
const base = target === 'github-pages' ? '/blaqreel' : undefined;

export default defineConfig({
  site,
  base,
  integrations: [
    starlight({
      title: 'BlaqReel',
      logo: { src: './src/assets/logo.svg', alt: '' },
      favicon: '/favicon.svg',
      description:
        "Promo videos and walkthroughs made from a Flutter app's real screens.",
      social: {
        github: 'https://github.com/Creative-Blaq-Studios/blaqreel',
      },
      expressiveCode: {
        themes: [blaqDarkTheme, 'github-light'],
        styleOverrides: {
          borderRadius: '0px',
          frames: { frameBoxShadowCssValue: 'none' },
        },
      },
      head: [
        { tag: 'link', attrs: { rel: 'preconnect', href: 'https://fonts.googleapis.com' } },
        { tag: 'link', attrs: { rel: 'preconnect', href: 'https://fonts.gstatic.com', crossorigin: true } },
        {
          tag: 'link',
          attrs: {
            rel: 'stylesheet',
            href: 'https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;500;600;700;800;900&family=JetBrains+Mono:wght@400;500;600&display=swap',
          },
        },
      ],
      customCss: ['./src/styles/custom.css'],
      sidebar: [
        {
          label: 'Start',
          items: [
            { label: 'Quick start', slug: 'start/quick-start' },
            { label: 'How it works', slug: 'start/how-it-works' },
            { label: 'Making a film', slug: 'start/making-a-film' },
            { label: 'Set it up in an app', slug: 'start/setup' },
            { label: 'Install with an agent', slug: 'start/install' },
          ],
        },
        {
          label: 'Films',
          items: [
            { label: 'Techniques', slug: 'techniques' },
            { label: 'Examples', slug: 'examples' },
            { label: 'Choosing techniques', slug: 'films/choosing-techniques' },
            { label: 'How a film moves', slug: 'films/motion' },
          ],
        },
        {
          label: 'Reference',
          items: [
            { label: 'The scene script', slug: 'reference/scene-script' },
            { label: 'The command line', slug: 'reference/command-line' },
            { label: 'Commands and formats', slug: 'reference/facts' },
            { label: 'The agent skill', slug: 'reference/skill' },
            { label: 'Speed and troubleshooting', slug: 'reference/troubleshooting' },
          ],
        },
        {
          label: 'Older JSON reels',
          collapsed: true,
          items: [
            { label: 'Narrated walkthroughs', slug: 'json/narrated' },
            { label: 'Narration reference', slug: 'json/narration' },
            { label: 'The 24 looks', slug: 'json/looks' },
            { label: 'Adding a look', slug: 'json/contributing-looks' },
            { label: 'The studio', slug: 'json/studio' },
            { label: 'Promos as data and as code', slug: 'json/specs' },
            { label: 'Style packs and building blocks', slug: 'json/packs' },
          ],
        },
        {
          label: 'Project',
          items: [
            { label: 'Developing BlaqReel', slug: 'project/developing' },
            { label: 'Changelog', slug: 'project/changelog' },
          ],
        },
      ],
    }),
  ],
});
