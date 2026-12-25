import { mkdir, open, readFile, readdir, rename, unlink } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import { resolve, dirname } from 'node:path';
import { pathToFileURL } from 'node:url';
import { renderBrief } from './render-brief.mjs';

async function readVaultPath(read, path) {
  try {
    return await read(path);
  } catch (error) {
    // A folder may be absent on a new vault, and LiveSync can move notes.
    if (error.code !== 'ENOENT') throw error;
  }
}

async function collectDailyTasks(vault) {
  const list = path => readVaultPath(dir => readdir(dir, { withFileTypes: true }), resolve(vault, path));
  const folders = ['Daily'];
  for (const month of await list('Archive') ?? []) {
    if (month.isDirectory() && /^\d{4}-\d{2}$/.test(month.name)) {
      folders.push(`Archive/${month.name}/Daily`);
    }
  }

  const notes = [];
  for (const folder of folders) {
    for (const entry of await list(folder) ?? []) {
      if (!entry.isFile() || !/^\d{4}-\d{2}-\d{2}\.md$/.test(entry.name)) continue;
      const path = `${folder}/${entry.name}`;
      const content = await readVaultPath(file => readFile(file, 'utf8'), resolve(vault, path));
      const tasks = [...(content ?? '').matchAll(/^[ \t]*(?:(?:[-*+]|\d+[.)])[ \t]+)?\[ \][ \t]+([^\r\n]+)/gm)]
        .map(match => match[1].trim())
        .filter(Boolean);
      if (tasks.length) {
        notes.push({ path: path.slice(0, -3), date: entry.name.slice(0, -3), tasks });
      }
    }
  }

  return notes.sort((a, b) => b.date.localeCompare(a.date) || a.path.localeCompare(b.path));
}

async function writeBrief(vault, markdown) {
  const target = resolve(vault, 'Briefing.md');
  await mkdir(dirname(target), { recursive: true, mode: 0o2770 });
  const temporary = `${target}.${randomUUID()}.tmp`;
  try {
    const file = await open(temporary, 'wx', 0o660);
    try { await file.writeFile(markdown, 'utf8'); await file.sync(); }
    finally { await file.close(); }
    await rename(temporary, target);
  } finally { await unlink(temporary).catch(error => { if (error.code !== 'ENOENT') throw error; }); }
  return target;
}

export async function main(env = process.env) {
  const vault = env.OBSIDIAN_VAULT_ROOT || '/var/lib/obsidian-vault';
  const now = new Date();
  const notes = await collectDailyTasks(vault);
  const target = await writeBrief(vault, renderBrief(now, notes));
  console.log(`Refreshed ${target}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main().catch(error => {
    console.error(`Daily brief failed: ${error.message}`);
    process.exitCode = 1;
  });
}
