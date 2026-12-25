# Obsidian workflow

- Open `Briefing.md` for today's daily note, unchecked items from current and archived daily notes, and links to meeting notes. The server refreshes this page at 06:45 Asia/Tehran each day.
- Enable the Obsidian **Daily notes** core plugin. Set the date format to `YYYY-MM-DD`, the new file location to `Daily`, and the template file location to `Templates/Daily`. Use **Open today's daily note** to create or open it.
- Create meeting notes manually in `Meetings` using `Templates/Meeting` if you want a starting point.

The running Markdown mirror is `/var/lib/obsidian-vault`. After the first LiveSync mirror completes, copy missing starter notes and templates with `sudo systemctl start obsidian-vault-seed`. Existing files are retained. Run `sudo systemctl start work-daily-brief` to refresh the briefing immediately.

## Move to the new workflow

Let your devices sync pending edits, then pause client sync. From the repository root on the server, run:

```console
sudo ./hosts/paranas/modules/work-automation/cutover-obsidian.sh
```

The script saves a local vault backup under `/var/backups/obsidian-vault/`. If you still need to activate the NixOS configuration, pass `--switch` to deploy the checkout's full `paranas` configuration before running the archive. Review any unrelated changes in the checkout before using that option.

The archive job moves older dated daily notes and all dated briefings to `Archive/YYYY-MM/`. Today's daily note, meeting notes, and attachments stay in place. LiveSync Bridge replicates the moves and the new briefing to CouchDB. Confirm the changes with a fresh test vault using the same remote before resetting your regular clients.

On each device, back up its local vault, then use **Reset Synchronisation on This Device** in Self-hosted LiveSync to fetch from CouchDB. See the [LiveSync recovery guide](https://github.com/vrtmrz/obsidian-livesync/blob/main/docs/recovery.md).
