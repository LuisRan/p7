import { openFirebase } from './firebase.js';

const [email, role] = process.argv.slice(2);
if (!email || !['admin', 'user'].includes(role)) {
  console.error('Usage: npm run role -- user@example.edu admin|user');
  process.exit(1);
}
const { auth, db } = openFirebase();
const { uid } = await auth.getUserByEmail(email);
await db.collection('profiles').doc(uid).update({ role });
console.log(`Role ${role} assigned to ${uid}`);
