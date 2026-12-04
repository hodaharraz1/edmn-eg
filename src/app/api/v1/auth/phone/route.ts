import { toHandler } from '@/server/api/http';
import { setMyPhoneRoute } from '@/server/api/routes/auth-social';

export const dynamic = 'force-dynamic';
export const POST = toHandler(setMyPhoneRoute);
