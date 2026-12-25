# LegalLink sign-in email delivery

LegalLink sends a security email when an existing account with a confirmed email address starts a new authenticated session. This applies to client, advocate, and admin accounts on the web and Android. The original account-creation session and routine token refreshes do not trigger an email.

## Sender setup

1. Add a domain you control to Resend and verify its DNS records. If the project controls and verifies `legallink.bd`, use `security@legallink.bd`, or choose another address on the verified domain. The Cloudflare Pages application URL can stay the same.
2. Create a sending-only Resend API key scoped to that domain.
3. Apply `20261226000003_login_emails.sql` to Supabase. Enable the worker on the production environment with these server-side Cloudflare Worker bindings.

| Binding | Value |
| --- | --- |
| `LOGIN_EMAIL_FROM` | The verified sender address without a display name. The worker adds the display name LegalLink. |
| `RESEND_API_KEY` | The sending-only key from Resend. Store it as a Worker secret. |
| `SUPABASE_SERVICE_ROLE_KEY` | The existing Supabase server key. Store it as a Worker secret. |
| `SUPABASE_URL` | The hosted Supabase project URL. |

The worker leaves the queue untouched until all bindings are configured. The scheduled worker checks for new jobs every minute. Test with an authorized account after setup, and confirm receipt from the verified sender. Avoid sharing keys in tickets or chat.

## Delivery and retry behavior

Supabase creates one queue entry for each new session. The queue contains the account ID and sign-in time. The worker looks up the confirmed address when preparing delivery, and the email contains the sign-in time with no sign-in links. Temporary failures retry for up to 12 hours with the same delivery key. Queue entries older than seven days are removed by the worker.
