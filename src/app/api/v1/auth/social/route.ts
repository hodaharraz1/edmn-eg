import { toHandler } from '@/server/api/http';
import { socialSignInRoute } from '@/server/api/routes/auth-social';

export const dynamic = 'force-dynamic';
export const POST = toHandler(socialSignInRoute);
