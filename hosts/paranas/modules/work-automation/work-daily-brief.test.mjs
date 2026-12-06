import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { collectSources, makeClient, reportWindow, writeBrief } from './work-daily-brief.mjs';
import { renderBrief } from './render-brief.mjs';

const window = reportWindow(new Date('2026-10-15T03:15:00Z'));
const config = {
  GITLAB_BASE_URL: 'https://gitlab.test', GITLAB_PROJECT_ID: 'group/project', GITLAB_API_TOKEN: 'gitlab-secret',
};
const privateConfig = { reportTitle: 'Work', gitlabProjectWebUrl: 'https://gitlab.test/project' };
const reply = (body, status = 200, headers = {}) => new Response(JSON.stringify(body), { status, headers });

test('report dates follow Tehran midnight, including year rollover', () => {
  assert.equal(window.reportDate, '2026-10-14');
  assert.equal(window.since, '2026-10-13T20:30:00.000Z');
  assert.equal(window.until, '2026-10-14T20:30:00.000Z');
  assert.equal(reportWindow(new Date('2027-01-01T03:15:00Z')).reportDate, '2026-12-31');
});

test('GitLab pagination retains every page and rejects looping page numbers', async () => {
  const gitlab = makeClient('https://gitlab.test', {}, 'gitlab', async url =>
    url.searchParams.get('page') === '1' ? reply([{ id: 1 }], 200, { 'x-next-page': '2' }) : reply([{ id: 2 }]));
  assert.deepEqual(await gitlab('items'), [{ id: 1 }, { id: 2 }]);
  const loop = makeClient('https://gitlab.test', {}, 'gitlab', async () => reply([], 200, { 'x-next-page': '1' }));
  await assert.rejects(loop('items'), /repeated pagination cursor/);
});

test('GitLab project URLs accept numeric, raw, and n8n-encoded project IDs', async () => {
  for (const [projectId, expected] of [
    ['42', '42'],
    ['group/project', 'group%2Fproject'],
    ['group%2Fproject', 'group%2Fproject'],
    ['group%2Fsubgroup%2Fproject', 'group%2Fsubgroup%2Fproject'],
  ]) {
    const paths = [];
    await collectSources({ ...config, GITLAB_PROJECT_ID: projectId }, window, async url => {
      if (url.host === 'gitlab.test') paths.push(url.pathname);
      return reply([]);
    });
    assert.deepEqual(paths, [
      `/api/v4/projects/${expected}/repository/commits`,
      `/api/v4/projects/${expected}/merge_requests`,
      `/api/v4/projects/${expected}/pipelines`,
    ]);
  }
});

test('empty GitLab activity still produces a daily brief; upstream failure cannot replace it', async () => {
  const vault = await mkdtemp(join(tmpdir(), 'work-brief-'));
  try {
    const { gitlab } = await collectSources(config, window, async () => reply([]));
    const brief = renderBrief(gitlab, { meetings: [], calendarConfigured: false }, privateConfig);
    assert.match(brief.markdown, /0 GitLab commit/);
    assert.match(brief.markdown, /Calendar feed is not configured/);
    const target = await writeBrief(vault, brief.fileName, brief.markdown);
    await assert.rejects(collectSources(config, window, async () => reply({}, 503)), /gitlab: HTTP 503/);
    assert.equal(await readFile(target, 'utf8'), brief.markdown);
    await writeBrief(vault, brief.fileName, 'replacement\n');
    assert.equal(await readFile(target, 'utf8'), 'replacement\n');
  } finally { await rm(vault, { recursive: true, force: true }); }
});

test('briefing requires only GitLab, preserves calendar outages and Markdown escapes', async () => {
  const calls = [];
  const { gitlab } = await collectSources(config, window, async (url, options) => {
    calls.push(url.href);
    assert.equal(url.host, 'gitlab.test');
    assert.equal(options.redirect, 'error');
    assert.equal(options.headers['PRIVATE-TOKEN'], 'gitlab-secret');
    return reply(url.pathname.endsWith('/commits') ? [{ title: 'Fix | thing\nnow', short_id: 'abc123', author_name: 'Alice' }] : []);
  });
  assert.equal(calls.length, 3);
  const brief = renderBrief(gitlab, { meetings: [], calendarAvailable: false }, privateConfig);
  assert.ok(brief.markdown.includes('Fix \\| thing now'));
  assert.match(brief.markdown, /Calendar feed unavailable/);
  assert.match(brief.markdown, /GitLab commits/);
  assert.doesNotMatch(brief.markdown, /plane|current cycle|deadlines/i);
  assert.ok(brief.markdown.startsWith('---\ntype: briefing\n'));
});
