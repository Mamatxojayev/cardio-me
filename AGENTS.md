<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.

## What Lovable manages

Rules outside this block are the project's own. Change the pieces below in
Lovable, not by hand. With the [Lovable MCP](https://mcp.lovable.dev)
connected, `send_message` asks Lovable to do it; otherwise ask the user to
use the editor.

- **Database.** Do not add or edit `supabase/migrations/` or `drizzle/`.
  Ask Lovable to change the schema.
- **Generated files.** Do not edit a file whose header says it is automatically
  generated.
- **AI gateway.** Keep model calls on Lovable's gateway, and keep
  `LOVABLE_API_KEY` out of browser code.
- **Connectors.** Lovable provides native connectors. `list_connectors` shows
  which are enabled; `get_connector_setup_url` only returns the dashboard link. When a
  connector is enabled, calls go through the connector gateway and need
  `LOVABLE_API_KEY`. When Lovable does not provide one, users can bring their
  own key and store it in Secrets.
- **Secrets.** Lovable manages them. Do not put secret values in the repo.
<!-- LOVABLE:END -->

## Project rules

- UI copy lives in `src/lib/i18n.tsx` as `[uz, ru, en]` entries read with `t(key)`; never hard-code visible text in a component. Why: every screen must work in all three languages.
- Database rows carry `_uz/_ru/_en` columns, picked with `loc(lang, ...)`. Why: catalog content is translated too.
- Public catalog reads go through `src/lib/catalog.functions.ts` (publishable-key client, anon SELECT policy); signed-in reads and writes go through `src/lib/account.functions.ts` with `requireSupabaseAuth`. Why: public pages render on the server without a session.
- Input rules shared by form and server live in `src/lib/booking-schema.ts`, tested in `src/test/`. Why: one definition of a valid visit request.
- Patients change a visit only through the `cancel_appointment` database function; the table has no UPDATE grant. Why: patients must not confirm or edit visits.
- Signed-in pages live under `src/routes/_authenticated/`; `useAuth` (`src/hooks/use-auth.tsx`) is the only auth-state subscriber. Why: one gate, one listener.
