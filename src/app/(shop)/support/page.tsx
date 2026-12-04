import type { Metadata } from 'next';
import ContactPage from '../contact/page';

export const metadata: Metadata = {
  title: 'الدعم والتواصل',
  description: 'الدعم والتواصل مع فريق اضمن: تذكرة من حسابك، أو البريد لو مش قادر تدخل.',
  alternates: { canonical: '/support' },
};

/** Public support URL (used by the App Store listing): same content as /contact, which stays as an alias. */
export default ContactPage;
