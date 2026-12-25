import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdir, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { main } from './work-daily-brief.mjs';
import { renderBrief } from './render-brief.mjs';

test('daily note links follow the Tehran date across midnight', () => {
  const brief = renderBrief(new Date('2026-12-31T21:00:00Z'), []);
  assert.match(brief, /date: 2027-01-01/);
  assert.match(brief, /\[\[Daily\/2027-01-01\|Today's daily note\]\]/);
});

test('the briefing lists unchecked items from active and archived daily notes', async () => {
  const vault = await mkdtemp(join(tmpdir(), 'work-brief-'));
  const env = { OBSIDIAN_VAULT_ROOT: vault };
  try {
    await main(env);
    const target = join(vault, 'Briefing.md');
    assert.match(await readFile(target, 'utf8'), /No open checkboxes/);

    for (const folder of ['Daily', 'Archive/2026-11/Daily', 'Meetings']) {
      await mkdir(join(vault, folder), { recursive: true });
    }
    const daily = join(vault, 'Daily/2026-12-08.md');
    await writeFile(daily, [
      '- [ ] Active task',
      '  * [ ] Nested task',
      '1. [ ] Ordered task',
      '[ ] Standalone task',
      '- [x] Finished task',
      '- [X] Also finished',
      '- [-] Cancelled task',
      '- [ ] ',
      'Ordinary text',
    ].join('\r\n'));
    const archived = join(vault, 'Archive/2026-11/Daily/2026-11-26.md');
    await writeFile(archived, '- [ ] Archived task\n');
    await writeFile(join(vault, 'Meetings/Review.md'), '- [ ] Meeting action\n');

    await main(env);
    const brief = await readFile(target, 'utf8');
    assert.match(brief, /\[\[Daily\/2026-12-08\|2026-12-08\]\]\n  - Active task\n  - Nested task\n  - Ordered task\n  - Standalone task/);
    assert.match(brief, /\[\[Archive\/2026-11\/Daily\/2026-11-26\|2026-11-26\]\]\n  - Archived task/);
    assert.doesNotMatch(brief, /Finished|finished|Cancelled task|Ordinary text|Meeting action|GitLab|Calendar|Plane/);

    await writeFile(daily, '- [x] Active task\n');
    await writeFile(archived, '- [x] Archived task\n');
    await main(env);
    assert.match(await readFile(target, 'utf8'), /No open checkboxes/);
    assert.deepEqual((await readdir(vault)).sort(), ['Archive', 'Briefing.md', 'Daily', 'Meetings']);
  } finally {
    await rm(vault, { recursive: true, force: true });
  }
});
