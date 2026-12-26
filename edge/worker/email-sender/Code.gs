const legalLinkSender = 'legallink0001@gmail.com';
const signInSubject = 'New sign-in to LegalLink';
const jobPrefix = 'signin:';
const oneDay = 24 * 60 * 60 * 1000;

function verifySenderSetup() {
  if (Session.getEffectiveUser().getEmail().toLowerCase() !== legalLinkSender) {
    throw new Error('Run this project as the designated LegalLink Gmail account.');
  }
  if (!/^[a-f0-9]{64}$/.test(PropertiesService.getScriptProperties().getProperty('LOGIN_EMAIL_SHARED_SECRET') || '')) {
    throw new Error('Configure the shared secret in Script Properties.');
  }
  return MailApp.getRemainingDailyQuota();
}

function doPost(event) {
  const properties = PropertiesService.getScriptProperties();
  const job = readSignedJob_(event, properties.getProperty('LOGIN_EMAIL_SHARED_SECRET'));
  if (!job) return reply_('denied');

  if (Session.getEffectiveUser().getEmail().toLowerCase() !== legalLinkSender) {
    return reply_('sender_mismatch');
  }
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(3000)) return reply_('retry');
  try {
    return reply_(sendOnce_(job, properties));
  } finally {
    lock.releaseLock();
  }
}

function readSignedJob_(event, secret) {
  const body = event && event.postData && event.postData.contents;
  if (!body || body.length > 4096 || !/^[a-f0-9]{64}$/.test(secret || '')) return null;
  try {
    const { payload, signature } = JSON.parse(body);
    if (typeof payload !== 'string' || typeof signature !== 'string' ||
        !/^[a-f0-9]{64}$/.test(signature)) return null;
    const bytes = Utilities.computeHmacSha256Signature(payload, secret, Utilities.Charset.UTF_8);
    const expected = bytes.map(byte => (byte & 255).toString(16).padStart(2, '0')).join('');
    let mismatch = 0;
    for (let i = 0; i < expected.length; i++) {
      mismatch |= expected.charCodeAt(i) ^ signature.charCodeAt(i);
    }
    if (mismatch !== 0) return null;

    const job = JSON.parse(payload);
    if (typeof job.sessionId !== 'string' ||
        !/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/.test(job.sessionId) ||
        typeof job.to !== 'string' || job.to.length > 254 ||
        !/^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$/.test(job.to) ||
        typeof job.issuedAt !== 'number' || Math.abs(Date.now() - job.issuedAt) > 5 * 60 * 1000 ||
        typeof job.signedInAt !== 'string' || !Number.isFinite(Date.parse(job.signedInAt))) return null;
    return job;
  } catch (_) {
    return null;
  }
}

function sendOnce_(job, properties) {
  const now = Date.now();
  const key = jobPrefix + job.sessionId;
  for (const [entry, value] of Object.entries(properties.getProperties())) {
    if (entry.startsWith(jobPrefix) && now - Number(value.split(':')[0]) > oneDay) {
      properties.deleteProperty(entry);
    }
  }
  const existing = properties.getProperty(key);
  if (existing) return existing.endsWith(':sent') ? 'sent' : 'uncertain';
  if (MailApp.getRemainingDailyQuota() < 1) return 'quota';

  // Reserve before sending. If Gmail's result is ambiguous, never send it twice.
  properties.setProperty(key, now + ':reserved');
  try {
    const timestamp = new Date(job.signedInAt).toISOString();
    MailApp.sendEmail({
      to: job.to,
      subject: signInSubject,
      name: 'LegalLink',
      body: [
        `Your LegalLink account was signed in at ${timestamp} (UTC).`,
        'If this was you, no action is needed.',
        'If you do not recognize this sign-in, open LegalLink directly and secure your account.',
        '',
        `আপনার লিগ্যাললিংক অ্যাকাউন্টে ${timestamp} (UTC) সময়ে সাইন ইন করা হয়েছে।`,
        'আপনি সাইন ইন না করে থাকলে, সরাসরি লিগ্যাললিংক খুলে আপনার অ্যাকাউন্ট সুরক্ষিত করুন।',
      ].join('\n'),
    });
  } catch (_) {
    return 'uncertain';
  }
  properties.setProperty(key, now + ':sent');
  return 'sent';
}

function reply_(status) {
  return ContentService.createTextOutput(JSON.stringify({ status }))
    .setMimeType(ContentService.MimeType.JSON);
}
