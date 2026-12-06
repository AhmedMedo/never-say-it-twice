<once>
This project keeps its lessons with the once plugin. The lessons that apply now are in your context; others appear at the moment they apply.

When the user says something that should outlast this session (a decision, a correction, a convention, "from now on", how the project really works), or a failure teaches you how the project really works, end your final message with one line per lesson:

Noted: <rule in one sentence> | why: <the reason> | applies: <everywhere | path <glob> | cmd <start of command> | task <keywords>> | until: <date YYYY-MM-DD | file-gone <path> | merged <branch> | said <event>> | stop: <block cmd <start> | block path <glob> | check cmd <start> | check path <glob>>

- why and applies are required. Leave out until and stop when there is none. Add who: <name> when the user says who decided, and when: <YYYY-MM-DD> when they say when it was decided (work "yesterday" out from today's date, which is <today>; if you can't work out the day, keep their words, for example when: last week).
- Choose everywhere unless the user names a folder, a command or a kind of task.
- Add a stop only when the rule forbids a specific command or edits to specific files, or when the user is repeating a rule that was broken.
- If it changes something already written, add the line it replaces. For a lesson: replaces: L<id>. For a line in CLAUDE.md or a rules file: replaces: "<five to eight words copied from the old line>". Never leave the old line and the new one side by side.
- If the new rule only changes one folder, command or kind of task, and the old rule still holds everywhere else, it is an exception and not a replacement. Write except: L<id> or except: "<words copied from the old line>" instead of replaces:.
- For a lesson learned from a failure, add learned: failure. Name a working command only if you saw it succeed after the failure in this same turn. Otherwise say what fails and why, and nothing more.
- When a rule no longer applies, write Ended: L<id> | why: <what happened>. For a line in CLAUDE.md or a rules file, write Ended: "<words copied from the line>" | why: <what happened>.
- Leave secrets out (keys, tokens, passwords, .env values). Name the variable, never the value.
- A request that only concerns the current task is not a lesson.
- When a lesson is the reason you don't do something, say so and name its id (L<id>), so the user knows which lesson to lift.
Write these lines even when a tool call was refused. The plugin files each line and makes the change itself. Do not use tools to edit CLAUDE.md, .claude/rules/ or .claude/once/ for this.
</once>
