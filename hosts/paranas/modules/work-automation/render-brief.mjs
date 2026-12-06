// Render GitLab activity and the calendar audit into the daily briefing.
export function renderBrief(gitlab, calendar, privateConfig) {
  const meetings = Array.isArray(calendar.meetings) ? calendar.meetings : [];
  const esc = value => String(value ?? '').replace(/\|/g, '\\|').replace(/\r?\n/g, ' ');
  const link = (label, url) => url ? `[${esc(label)}](${url})` : esc(label);
  const jalaliDate = value => {
    const parts = new Intl.DateTimeFormat('en-US-u-ca-persian', { timeZone: 'Asia/Tehran', year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(new Date(value));
    const get = type => parts.find(part => part.type === type)?.value || '';
    return `${get('year')}/${get('month')}/${get('day')}`;
  };
  const failedPipelines = gitlab.pipelines.filter(pipeline => ['failed', 'canceled'].includes(pipeline.status));
  const openMrs = gitlab.mergeRequests.filter(mr => mr.state === 'opened');
  const userSection = (title, values, userFor, render, empty = '- Nothing found.') => {
    const grouped = new Map();
    for (const value of values) {
      const user = userFor(value) || 'Unknown user';
      if (!grouped.has(user)) grouped.set(user, []);
      grouped.get(user).push(value);
    }
    const body = [...grouped].flatMap(([user, groupedValues]) => [`- **${esc(user)}**`, ...groupedValues.map(render)]);
    return [`## ${title}`, '', ...(body.length ? body : [empty]), ''];
  };
  const lines = [
    '---',
    'type: briefing',
    `date: ${gitlab.reportDate}`,
    `jalali_date: ${jalaliDate(gitlab.reportDate)}`,
    `generated_at: ${gitlab.generatedAt}`,
    'generated_by: work-automation',
    'sources:',
    '  - gitlab',
    '---',
    '',
    `# ${privateConfig.reportTitle} brief — ${jalaliDate(gitlab.reportDate)}`,
    '',
    '> [!info]',
    '> Generated from GitLab and the calendar audit. Personal notes and meeting context remain elsewhere in this vault.',
    '',
    '## Remaining todos from daily notes',
    '',
    '```tasks',
    'not done',
    String.raw`path regex matches /^(Daily\/\d{4}-\d{2}-\d{2}|Archive\/\d{4}-\d{2}\/Daily\/\d{4}-\d{2}-\d{2})\.md$/`,
    'sort by filename',
    '```',
    '',
    '## Meetings requiring documentation — past 30 days',
    '',
    ...(meetings.length ? meetings.map(meeting => `- ${jalaliDate(meeting.start)} ${String(meeting.start).slice(11, 16)} — [[${String(meeting.path).replace(/\.md$/, '')}|${esc(meeting.title)}]] — missing: ${meeting.missingSections.map(esc).join(', ')}`) : [calendar.calendarAvailable === false ? '- Calendar feed unavailable; meeting audit could not be completed.' : calendar.calendarConfigured ? '- All non-routine meetings in the past 30 days are documented.' : '- Calendar feed is not configured.']),
    '',
    '## At a glance',
    '',
    `- ${gitlab.commits.length} GitLab commit(s)`,
    `- ${openMrs.length} open merge request(s) touched since yesterday`,
    `- ${failedPipelines.length} failed or canceled pipeline(s)`,
    '',
    ...userSection('GitLab commits', gitlab.commits, commit => commit.author_name || commit.author_email, commit => `  - ${link(commit.title, commit.web_url)}${commit.short_id ? ` (\`${commit.short_id}\`)` : ''}`),
    ...userSection('Open merge requests touched yesterday', openMrs, mr => mr.author?.name || mr.author?.username, mr => `  - ${link(`!${mr.iid} ${mr.title}`, mr.web_url)}`),
    ...userSection('Pipelines needing attention', failedPipelines, pipeline => pipeline.user?.name || pipeline.user?.username, pipeline => `  - ${link(`#${pipeline.id} ${pipeline.ref || ''}`, pipeline.web_url)} — **${esc(pipeline.status)}**`),
    '## Source systems',
    '',
    `- [GitLab](${privateConfig.gitlabProjectWebUrl})`,
    ''
  ];
  const markdown = lines.join('\n');
  const fileName = `${gitlab.reportDate}.md`;
  return { reportDate: gitlab.reportDate, fileName, markdown };
}
