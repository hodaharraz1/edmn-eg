import Link from '@/ui/link';
import { Scale } from 'lucide-react';
import { storeDisputes } from '@/server/modules/mobile/postpurchase';
import { requireSellerActor } from '@/server/web/session';
import { formatDate } from '@/lib/format';
import { SellerForbidden } from '@/app/_components/seller-forbidden';
import { PageHeader } from '@/ui/data';
import { EmptyState, StatusChip } from '@/ui/feedback';

export const metadata = { title: 'النزاعات' };

/**
 * PKG-WEB-PARITY-01 row 47: نزاعات البائع — mirrors the app's store DisputesScreen (/seller/disputes):
 * every dispute where the store is the respondent, newest first, from the same storeDisputes
 * source the app uses.
 */
export default async function SellerDisputesPage() {
  const actor = await requireSellerActor('/seller/disputes');
  if (!actor.sellerPermissions?.has('orders.manage') && !actor.sellerPermissions?.has('returns.manage')) return <SellerForbidden />;
  const { items } = await storeDisputes(actor);
  return (
    <div>
      <PageHeader title="النزاعات" description="النزاعات المفتوحة ضد متجرك. فريق اضمن بيراجع كل نزاع على حسب أدلة الطرفين." />
      {items.length === 0 ? (
        <EmptyState icon={Scale} title="مفيش نزاعات" description="ونتمنى تفضل كده!" />
      ) : (
        <ul className="card divide-y divide-line">
          {items.map((d) => (
            <li key={d.id}>
              <Link href={`/seller/disputes/${d.id}`} className="flex flex-wrap items-center justify-between gap-2 p-4 text-sm hover:bg-page/50">
                <span>نزاع #{d.number} · {d.kind === 'DEAL' ? 'صفقة محمية' : 'طلب من السوق'} · {formatDate(new Date(d.createdAt))}</span>
                <StatusChip status={d.status} />
              </Link>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
