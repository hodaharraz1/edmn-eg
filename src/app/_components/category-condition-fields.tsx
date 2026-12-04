'use client';

import { useEffect, useState } from 'react';
import { normalizeSearch } from '@/server/core/text';
import { Field, Radio, Select } from '@/ui/form';

export interface CategoryOption {
  id: string;
  label: string;
  restricted: boolean;
  usedProhibited: boolean;
}

/**
 * PKG-CATEGORIES-02: category picker + condition radios that react to each other — when the chosen
 * category forbids used items (itself or an ancestor), «مستعمل» is disabled with an explanation and
 * the selection falls back to «جديد». The API enforces the same rule server-side.
 */
/**
 * One precomputed keyword -> category suggestion (PKG-CATEGORIES-02 addendum item 4): keywords are
 * normalized server-side and sorted longest-first, so the client just does a padded contains-match.
 */
export interface CategorySuggestionEntry {
  kw: string;
  id: string;
  label: string;
}

export function CategoryConditionFields({ categories, defaultCategoryId = '', defaultCondition = 'NEW', suggestions = [], titleFieldId = 'titleAr' }: { categories: CategoryOption[]; defaultCategoryId?: string; defaultCondition?: 'NEW' | 'USED'; suggestions?: CategorySuggestionEntry[]; titleFieldId?: string }) {
  const [categoryId, setCategoryId] = useState(defaultCategoryId);
  const [condition, setCondition] = useState<'NEW' | 'USED'>(defaultCondition);
  const [hint, setHint] = useState<CategorySuggestionEntry | null>(null);
  // Suggest a category while the seller types the product name: listen to the title field and match the
  // coverage keywords. Choosing the suggestion fills the select; typing on keeps the seller's own choice.
  useEffect(() => {
    if (!suggestions.length) return;
    const input = document.getElementById(titleFieldId) as HTMLInputElement | null;
    if (!input) return;
    const onInput = () => {
      const n = normalizeSearch(input.value);
      if (!n) return setHint(null);
      const padded = ` ${n} `;
      setHint(suggestions.find((s) => padded === ` ${s.kw} ` || padded.includes(` ${s.kw} `)) ?? null);
    };
    input.addEventListener('input', onInput);
    onInput();
    return () => input.removeEventListener('input', onInput);
  }, [suggestions, titleFieldId]);
  const current = categories.find((c) => c.id === categoryId);
  const usedBlocked = !!current?.usedProhibited;
  const effective = usedBlocked ? 'NEW' : condition;
  return (
    <>
      <Field label="التصنيف" htmlFor="categoryId" required hint="اختر أدق تصنيف مناسب — يحدد المواصفات المطلوبة وفئة رسوم خدمة اضمن">
        <Select id="categoryId" name="categoryId" required value={categoryId} onChange={(e) => setCategoryId(e.target.value)}>
          <option value="" disabled>
            اختر التصنيف
          </option>
          {categories.map((c) => (
            <option key={c.id} value={c.id}>
              {c.label}
              {c.restricted ? ' (مراجعة خاصة)' : ''}
            </option>
          ))}
        </Select>
        {hint && hint.id !== categoryId && (
          <button type="button" data-testid="category-suggestion" onClick={() => setCategoryId(hint.id)} className="mt-2 inline-flex items-center gap-1 rounded-full border border-brand-200 bg-brand-50 px-3 py-1 text-xs font-semibold text-brand-700 hover:bg-brand-100">
            نقترح التصنيف: {hint.label} — اضغط للاختيار
          </button>
        )}
      </Field>
      <fieldset className="space-y-2">
        <legend className="mb-1 text-sm font-medium">حالة المنتج</legend>
        <div className="grid gap-2 sm:grid-cols-2">
          <Radio name="condition" value="NEW" checked={effective === 'NEW'} onChange={() => setCondition('NEW')} label="جديد" description="منتج جديد لم يُستخدم" />
          <Radio
            name="condition"
            value="USED"
            checked={effective === 'USED'}
            onChange={() => setCondition('USED')}
            disabled={usedBlocked}
            label="مستعمل"
            description={usedBlocked ? 'هذا القسم لا يقبل منتجات مستعملة' : 'يتطلب صوراً حقيقية للقطعة وإفصاحاً عن العيوب'}
          />
        </div>
      </fieldset>
    </>
  );
}
