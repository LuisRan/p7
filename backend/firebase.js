import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';

export function openFirebase() {
  const projectId = process.env.GCLOUD_PROJECT ?? 'demo-aviso-campus';
  const emulated = Boolean(process.env.FIREBASE_AUTH_EMULATOR_HOST);
  if (emulated !== Boolean(process.env.FIRESTORE_EMULATOR_HOST) ||
      emulated !== projectId.startsWith('demo-')) {
    throw new Error('Set both emulators for demo-* projects only; use ADC in production.');
  }
  const app = initializeApp(emulated ? { projectId } : {
    projectId, credential: applicationDefault(),
  });
  const sendPush = emulated ? null : (message) => getMessaging(app).send(message);
  return { auth: getAuth(app), db: getFirestore(app), sendPush };
}
