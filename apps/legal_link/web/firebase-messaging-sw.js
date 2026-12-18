// Only public Firebase web configuration is supplied by the Flutter client.
const config = Object.fromEntries(new URL(self.location.href).searchParams);
importScripts('https://www.gstatic.com/firebasejs/13.4.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.4.0/firebase-messaging-compat.js');
firebase.initializeApp(config);
firebase.messaging().onBackgroundMessage(message => {
  if (!message.notification && message.data?.summary_id) {
    return self.registration.showNotification('LegalLink', {
      body: 'নতুন আইনি নোটিশ প্রকাশিত হয়েছে।',
      tag: message.data.summary_id
    });
  }
});
