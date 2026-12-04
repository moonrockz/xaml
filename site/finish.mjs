// Finishes the site that scripts/site.mbtx has built: highlights the code blocks with Shiki, for the light and the
// dark theme of Telescope, and adds site/extra.css to its styles.
//
// Usage: `node site/finish.mjs <site dir>`
import { appendFileSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createHighlighter } from 'shiki';

const languages = { mbt: 'moonbit', moonbit: 'moonbit', xml: 'xml', sh: 'shellscript', json: 'json', text: 'text' };
const themes = { light: 'github-light', dark: 'github-dark' };
const shiki = await createHighlighter({ themes: Object.values(themes), langs: Object.values(languages) });

const entities = { '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'", '&amp;': '&' };
const unescape = (text) => text.replace(/&(?:lt|gt|quot|#39|amp);/g, (entity) => entities[entity]);

const [dir] = process.argv.slice(2);
for (const name of readdirSync(dir, { recursive: true }).filter((name) => name.endsWith('.html'))) {
  const file = join(dir, name);
  const html = readFileSync(file, 'utf8').replace(
    /<pre><code class="language-([^"]+)">([\s\S]*?)<\/code><\/pre>/g,
    (block, language, code) => {
      const lang = languages[language];
      if (lang === undefined) throw new Error(`${name}: add the language ${language} to site/finish.mjs`);
      return shiki.codeToHtml(unescape(code).trimEnd(), { lang, themes, defaultColor: false });
    },
  );
  writeFileSync(file, html);
}
appendFileSync(join(dir, 'assets', 'site.css'), readFileSync(new URL('extra.css', import.meta.url), 'utf8'));
