import { toHandler } from '@/server/api/http';
import { authProviders } from '@/server/api/routes/auth-social';

export const dynamic = 'force-dynamic';
export const GET = toHandler(authProviders);
