import { setTimeout } from 'node:timers/promises';

export async function seedDemo({ auth, db, sendPush }) {
  if (sendPush) throw new Error('Demo accounts can only be created in the Firebase emulators.');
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
    const profile = db.collection('profiles').doc(uid);
    for (let attempt = 0; ; attempt++) {
      try {
        await profile.set({ displayName, role });
        break;
      } catch (error) {
        if (attempt >= 2 || ![4, 14].includes(error.code)) throw error;
        await setTimeout(1000 * (attempt + 1));
      }
    }
  }
  console.log('Demo ready: Ana, Bruno and Administración');
}
