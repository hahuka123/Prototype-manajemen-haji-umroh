import fs from 'node:fs';
import path from 'node:path';

/**
 * Migration lama yang tidak dijalankan lagi disimpan di
 * supabase/legacy_migrations. Test statis tetap boleh membacanya, tetapi
 * migration aktif harus berada di supabase/migrations.
 */
export function resolveMigrationPath(filename) {
  const active = path.resolve(process.cwd(), 'supabase/migrations', filename);
  if (fs.existsSync(active)) {
    return active;
  }
  return path.resolve(process.cwd(), 'supabase/legacy_migrations', filename);
}
