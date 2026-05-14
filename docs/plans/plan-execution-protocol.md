## Plan Execution Protocol

Speichere alle Pläne die Du erstellst in `./docs/plans/<id>.md` ab.

Bei Ausführung von Plänen in `./docs/*.md`:

1. Arbeite **eine Phase pro Session**. Niemals zwei Phasen in einem Kontext.
2. **Bevor eine Phase startet:** Lies den Plan + die letzte `<id>-handoff.md`. Bestätige kurz, was du ausführen wirst.
3. **Phase-Ende – strikt in dieser Reihenfolge:**
   a. Status im Plan-File auf `✅` setzen, Begründung in einem Satz.
   b. `./docs/plans/<id>-handoff-<N>.md` schreiben: Diff-Zusammenfassung, berührte Files, getroffene Annahmen, Startvoraussetzungen für Phase N+1, offene Risiken.
   c. `git commit -m "plan(<id>): phase <N> - <title>"`.
   d. STOP. Gib exakt aus: `✋ Phase <N> abgeschlossen. Jetzt: /clear → dann 'continue plan <id>'`.
4. **Context-Budget-Regel:** Wenn das System-Signal unter 50% remaining tokens fällt, beende die **aktuelle** Phase, starte aber keine neue. Stoppe wie in (3).
5. **Bei Resume nach /clear:** Lies `./docs/plans/<id>.md` + neueste `handoff-*.md` **bevor** du irgendeinen anderen File anfasst.
6. **Niemals** Phasen zusammenfassen oder mehrere Tasks parallel in einer Phase – das verwässert die Checkpoints.