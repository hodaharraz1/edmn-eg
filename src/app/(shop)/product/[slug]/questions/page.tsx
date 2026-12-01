import { HelpCircle } from 'lucide-react';
import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { askQuestionAction } from '@/app/_actions/qa';
import { QaList } from '@/app/_components/qa';
import { productDetailBySlug } from '@/server/modules/catalog/search';
import { listProductQuestions, viewerCanAnswerOnProduct } from '@/server/modules/qa/service';
import { viewerBlocksSeller } from '@/server/modules/safety/service';
import { customerActorOrNull, getWebSession } from '@/server/web/session';
import type { Actor } from '@/server/core/actor';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Breadcrumbs, Pagination } from '@/ui/data';
import { Input, Textarea } from '@/ui/form';
import Link from '@/ui/link';

export const metadata: Metadata = { title: 'أسئلة وأجوبة' };

/** PKG-QA-SELLERSTATS-01: full public Q&A list for a product, with search and pagination. */
export default async function ProductQuestionsPage(props: PageProps<'/product/[slug]/questions'>) {
  const { slug } = await props.params;
  const sp = await props.searchParams;
  const d = await productDetailBySlug(decodeURIComponent(slug));
  if (!d || (!d.visible && !d.product.publishedAt)) notFound();
  const p = d.product;
  if (await viewerBlocksSeller((await getWebSession())?.user.id, p.sellerId)) notFound();
  const back = `/product/${p.slug}`;
  const viewer = (await customerActorOrNull()) ?? ({ type: 'ANONYMOUS', userId: null, permissions: new Set() } as Actor);
  const q = typeof sp.q === 'string' && sp.q.trim() ? sp.q.trim() : null;
  const page = typeof sp.page === 'string' ? sp.page : '1';
  const [qa, canAnswer] = await Promise.all([listProductQuestions(p.id, viewer, { page, search: q }), viewer.userId ? viewerCanAnswerOnProduct(viewer, p.id) : null]);
  const pages = Math.max(1, Math.ceil(qa.total / qa.limit));
  const hrefFor = (n: number) => `/product/${p.slug}/questions?${new URLSearchParams({ ...(q ? { q } : {}), page: String(n) }).toString()}`;
  return (
    <div className="container-page space-y-6 py-6">
      <Breadcrumbs
        items={[
          { label: 'الرئيسية', href: '/' },
          { label: p.titleAr, href: back },
          { label: 'أسئلة وأجوبة' },
        ]}
      />
      <div className="flex items-center justify-between gap-3">
        <h1 className="flex items-center gap-2 text-xl font-bold text-brand-950">
          <HelpCircle className="size-5" aria-hidden /> أسئلة وأجوبة ({qa.total})
        </h1>
        <Link href={back} className="text-sm font-semibold text-brand-700 underline">
          رجوع للمنتج
        </Link>
      </div>
      <form method="get" className="flex items-center gap-2">
        <Input name="q" defaultValue={q ?? ''} placeholder="دوّر في الأسئلة…" aria-label="دوّر في الأسئلة" className="max-w-sm" />
        <button type="submit" className="rounded-xl bg-brand-700 px-4 py-2 text-sm font-semibold text-white">
          دوّر
        </button>
      </form>
      <section className="card space-y-4 p-5">
        {qa.questions.length === 0 ? (
          <p className="text-sm text-muted">{q ? 'مفيش أسئلة مطابقة للبحث.' : 'لسه محدش سأل. اسأل أول سؤال.'}</p>
        ) : (
          <QaList questions={qa.questions} back={`${back}/questions`} signedIn={!!viewer.userId} canAnswer={canAnswer} isUsed={p.condition === 'USED'} />
        )}
        <Pagination page={qa.page} pages={pages} hrefFor={hrefFor} />
      </section>
      {viewer.userId ? (
        <section className="card space-y-2 p-5">
          <ActionForm action={askQuestionAction} className="space-y-2" successMessage="سؤالك اتنشر">
            <input type="hidden" name="productId" value={p.id} />
            <input type="hidden" name="back" value={back} />
            <Textarea name="questionText" required minLength={3} maxLength={1000} rows={2} placeholder="اسأل البائع عن المنتج…" aria-label="سؤالك" />
            <p className="text-xs text-muted">مينفعش تكتب أرقام أو روابط. التعامل لازم يفضل جوه أضمن علشان فلوسك تبقى محمية.</p>
            <SubmitButton size="sm">اسأل</SubmitButton>
          </ActionForm>
        </section>
      ) : (
        <p className="text-sm">
          <Link href={`/login?next=${encodeURIComponent(back)}`} className="font-semibold text-brand-700 underline">
            سجّل دخولك علشان تسأل
          </Link>
        </p>
      )}
    </div>
  );
}
