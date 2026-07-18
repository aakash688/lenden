import { createMiddlewareClient } from '@supabase/auth-helpers-nextjs';
import { NextResponse } from 'next/server';
import type { NextRequest } from 'next/server';

export async function middleware(req: NextRequest) {
  const res = NextResponse.next();
  const supabase = createMiddlewareClient({ req, res });

  const {
    data: { session },
  } = await supabase.auth.getSession();

  // Allow access to login page
  if (req.nextUrl.pathname === '/login') {
    if (session) {
      // Check if user is admin
      const { data: userData } = await supabase
        .from('users')
        .select('role, status')
        .eq('id', session.user.id)
        .single();

      if (userData?.role === 'super_admin' && userData?.status === 'active') {
        return NextResponse.redirect(new URL('/dashboard', req.url));
      }
    }
    return res;
  }

  // Protect dashboard routes
  if (req.nextUrl.pathname.startsWith('/dashboard') || req.nextUrl.pathname.startsWith('/vendors') || 
      req.nextUrl.pathname.startsWith('/users') || req.nextUrl.pathname.startsWith('/analytics') ||
      req.nextUrl.pathname.startsWith('/reports') || req.nextUrl.pathname.startsWith('/health') ||
      req.nextUrl.pathname.startsWith('/requests')) {
    if (!session) {
      return NextResponse.redirect(new URL('/login', req.url));
    }

    // Check if user is admin
    const { data: userData } = await supabase
      .from('users')
      .select('role, status')
      .eq('id', session.user.id)
      .single();

    if (!userData || userData.role !== 'super_admin' || userData.status !== 'active') {
      return NextResponse.redirect(new URL('/login', req.url));
    }
  }

  return res;
}

export const config = {
  matcher: ['/((?!api|_next/static|_next/image|favicon.ico).*)'],
};
