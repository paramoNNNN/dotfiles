export function renderBrief(now, notes) {
  const timeZone = 'Asia/Tehran';
  const dateParts = new Intl.DateTimeFormat('en-CA', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(now);
  const part = type => dateParts.find(entry => entry.type === type).value;
  const today = `${part('year')}-${part('month')}-${part('day')}`;
  const titleDate = new Intl.DateTimeFormat('en-US-u-ca-persian', {
    timeZone, year: 'numeric', month: 'long', day: 'numeric',
  }).format(now);

  return [
    '---',
    'type: briefing',
    `date: ${today}`,
    `generated_at: ${now.toISOString()}`,
    'generated_by: work-automation',
    '---',
    '',
    `# Briefing — ${titleDate}`,
    '',
    `[[Daily/${today}|Today's daily note]]`,
    '',
    '## Open checkboxes from daily notes',
    '',
    ...(notes.length ? notes.flatMap(({ path, date, tasks }) => [
      `- [[${path}|${date}]]`,
      ...tasks.map(task => `  - ${task}`),
    ]) : ['No open checkboxes.']),
    '',
    '## Meeting notes',
    '',
    '```query',
    'path:"Meetings/" -file:"README"',
    '```',
    '',
    '## Archived daily notes',
    '',
    '```query',
    String.raw`path:/^Archive\/\d{4}-\d{2}\/Daily\/\d{4}-\d{2}-\d{2}\.md$/`,
    '```',
    '',
    '## Archived briefings',
    '',
    '```query',
    String.raw`path:/^Archive\/\d{4}-\d{2}\/Briefings\/\d{4}-\d{2}-\d{2}\.md$/`,
    '```',
    '',
  ].join('\n');
}
