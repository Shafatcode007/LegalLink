# LegalLink sign-in email delivery

LegalLink sends a security email from **LegalLink <LegalLink0001@gmail.com>** when an existing account with a confirmed email address starts a new authenticated session. Client, advocate, and admin accounts use the same flow on web and Android. Initial signup and routine token refreshes do not send an alert.

## Authorize the sender

1. Sign in to Google Apps Script as `LegalLink0001@gmail.com` and create a standalone project. Add [Code.gs](../edge/worker/email-sender/Code.gs) and the [manifest](../edge/worker/email-sender/appsscript.json). To edit the manifest, enable its display under Project Settings.
2. Generate a 32-byte random value encoded as 64 lowercase hex characters. Keep it in a secure location. Set `LOGIN_EMAIL_SHARED_SECRET` to that value in the Apps Script project’s **Script Properties**.
3. Run `verifySenderSetup` and authorize its permissions to send email and verify the sender account.
4. Deploy the script as a **Web app**, with **Execute as** set to yourself and **Who has access** set to **Anyone**. The endpoint rejects requests without a valid LegalLink signature. Copy the deployment URL ending in `/exec`.

## Connect LegalLink

Apply `20261226000005_login_emails.sql` to Supabase and set the following bindings on the production Cloudflare Worker.

| Binding | Value |
| --- | --- |
| `LOGIN_EMAIL_SCRIPT_URL` | The Google Apps Script deployment URL ending in `/exec`. |
| `LOGIN_EMAIL_SHARED_SECRET` | The same value configured in Script Properties. Store it as a Worker secret. |
| `SUPABASE_SERVICE_ROLE_KEY` | The existing Supabase server key. Store it as a Worker secret. |
| `SUPABASE_URL` | The hosted Supabase project URL. |

Live delivery stays disabled until the sender is configured. The scheduled Worker checks for new jobs every minute. Test with an authorized account and check that the email comes from `LegalLink0001@gmail.com`. Keep passwords and secrets out of chat, source control, and tickets.

## Quotas and retries

The queue contains the account ID and sign-in time. The worker looks up the confirmed email address when delivering the alert. Temporary failures, including a full mail quota, are retried for up to 12 hours. Apps Script uses the session ID to prevent duplicate alerts and avoids resending when Gmail returns an ambiguous error. The worker removes queue entries older than seven days.

Google currently documents a daily limit of 100 recipients for consumer Apps Script accounts. This sender is suitable for low-volume use. [Apps Script quotas](https://developers.google.com/apps-script/guides/services/quotas)
