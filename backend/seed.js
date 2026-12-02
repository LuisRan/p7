import { openFirebase } from './firebase.js';

if (!process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error('Demo accounts can only be created in the Firebase emulators.');
}
const { auth, db } = openFirebase();
const accounts = [
  { uid: 'demo-ana', email: 'ana@example.test', displayName: 'Ana · Estudiante', role: 'user' },
  { uid: 'demo-bruno', email: 'bruno@example.test', displayName: 'Bruno · Estudiante', role: 'user' },
  { uid: 'demo-admin', email: 'admin@example.test', displayName: 'Administración', role: 'admin' },
];
for (const { uid, email, displayName, role } of accounts) {
  try {
    await auth.createUser({ uid, email, password: 'AvisoDemo2026!', emailVerified: true });
  } catch (error) {
    if (error.code !== 'auth/uid-already-exists') throw error;
  }
  await db.collection('profiles').doc(uid).set({ displayName, role });
}
console.log('Demo ready: Ana, Bruno and Administración');
