import { toHandler } from '@/server/api/http';
import { socialLinkRoute } from '@/server/api/routes/auth-social';

export const dynamic = 'force-dynamic';
export const POST = toHandler(socialLinkRoute);
