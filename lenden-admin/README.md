# LenDen Admin Panel

Web-based admin panel for managing the LenDen B2B Commerce Platform.

## Features

### 📊 Dashboard
- Real-time platform metrics
- Total vendors, buyers, orders
- Pending requests alerts
- Recent activity feed
- Quick stats overview

### 👥 Vendor Management
- View all vendors
- Create vendors directly
- Approve/reject vendor upgrade requests
- Suspend/reactivate vendors
- View vendor details & statistics
- Monitor vendor activity

### 🛒 Buyer Management
- View all registered buyers
- Monitor buyer activity
- View buyer statistics

### 📦 Orders Management
- View all purchase orders
- Filter by status, date
- Monitor order flow
- Track order completion

### 💰 Invoices & Payments
- View all invoices
- Track payment status
- Monitor outstanding amounts
- Payment confirmation tracking

### 📈 Analytics
- Platform-wide metrics
- User growth trends
- Revenue analytics
- Order trends
- Top vendors by revenue

### ⚙️ Settings
- Account management
- Platform configuration
- API status monitoring
- Email/SMS settings

## Tech Stack

- **Framework:** Next.js 14 (App Router)
- **Language:** TypeScript
- **Styling:** TailwindCSS
- **Database:** Supabase (PostgreSQL)
- **Authentication:** Supabase Auth
- **Deployment:** Vercel
- **Icons:** Lucide React

## Setup

### 1. Install Dependencies

```bash
cd lenden-admin
npm install
```

### 2. Configure Environment Variables

Create `.env.local` file:

```env
NEXT_PUBLIC_SUPABASE_URL=https://your-project.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=your-anon-key
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
```

### 3. Run Development Server

```bash
npm run dev
```

Open [http://localhost:3000](http://localhost:3000) in your browser.

### 4. Login

Use your super_admin account credentials:
- Email: admin@lenden.app (or your configured email)
- Password: (your password)

## Project Structure

```
lenden-admin/
├── app/
│   ├── (auth)/
│   │   └── login/              # Login page
│   ├── (dashboard)/            # Protected dashboard routes
│   │   ├── layout.tsx          # Dashboard layout with sidebar
│   │   ├── dashboard/          # Main dashboard
│   │   ├── vendors/            # Vendor management
│   │   │   ├── page.tsx        # Vendor list
│   │   │   ├── create/         # Create vendor
│   │   │   └── [id]/           # Vendor detail
│   │   ├── buyers/             # Buyer management
│   │   ├── requests/           # Vendor upgrade requests
│   │   ├── orders/             # Orders management
│   │   ├── invoices/           # Invoices management
│   │   ├── payments/           # Payments management
│   │   ├── analytics/          # Analytics dashboard
│   │   └── settings/           # Settings
│   ├── layout.tsx              # Root layout
│   └── globals.css             # Global styles
│
├── components/
│   ├── layout/
│   │   ├── Sidebar.tsx         # Navigation sidebar
│   │   └── Header.tsx          # Top header
│   └── vendors/
│       ├── suspend-vendor-dialog.tsx      # Suspend dialog
│       ├── SuspendVendorButton.tsx        # Suspend button
│       ├── ActivateVendorButton.tsx       # Activate button
│       └── ApproveRejectButtons.tsx       # Request approval
│
├── lib/
│   ├── supabase/
│   │   └── client.ts           # Supabase client
│   └── utils/
│       └── format.ts           # Formatting utilities
│
└── types/                      # TypeScript type definitions
```

## Pages Overview

### /dashboard
Main dashboard with platform overview, metrics cards, and recent activity.

### /vendors
- **List:** View all vendors with filters
- **Create:** Direct vendor onboarding form
- **Detail:** Comprehensive vendor profile with stats

### /requests
Review and approve/reject vendor upgrade requests from buyers.

### /buyers
View all registered buyers with activity metrics.

### /orders
Monitor all purchase orders across the platform with filters.

### /invoices
Track all invoices, payment status, and outstanding amounts.

### /payments
View all payment transactions and confirmations.

### /analytics
Platform-wide analytics with charts and trends.

### /settings
Admin account settings and platform configuration.

## Key Features

### Authentication & Authorization
- Super admin only access
- Protected routes
- Session management
- Auto-redirect if not authenticated

### Real-Time Data
- Server components for fresh data
- Automatic revalidation
- No stale data

### Responsive Design
- Mobile-friendly
- Tablet optimized
- Desktop-first approach

### User Experience
- Clean, modern interface
- Intuitive navigation
- Quick actions
- Status indicators
- Search functionality

## Vendor Management Features

### Direct Onboarding
1. Admin enters vendor details
2. System creates account
3. Vendor receives SMS with credentials
4. Vendor can login immediately

### Upgrade Request Approval
1. Buyer requests vendor upgrade
2. Admin reviews request
3. Admin approves/rejects with reason
4. User notified via push + SMS

### Suspension System
1. Admin can suspend vendor
2. Vendor hidden from search
3. Existing customers see "unavailable"
4. Vendor sees read-only mode
5. Grace period configurable
6. Reactivation with one click

## Data Displayed

### Dashboard
- Total vendors, buyers
- Active vendor count
- Pending requests
- Recent vendor signups

### Vendor Detail Page
- Business information
- Account status
- Total orders
- Total revenue
- Outstanding amount
- Customer count
- Catalog item count
- Quick action buttons

### Analytics
- GMV (Gross Merchandise Value)
- Revenue collected
- Total outstanding
- Active users
- Order trends
- Revenue trends
- Top vendors

## Admin Actions

### Vendor Actions
- ✅ Create vendor directly
- ✅ Approve upgrade request
- ✅ Reject upgrade request
- ✅ Suspend vendor
- ✅ Reactivate vendor
- ✅ View vendor details
- ✅ View vendor catalog
- ✅ View vendor orders
- ✅ Send notifications

### Platform Actions
- ✅ Monitor metrics
- ✅ View all transactions
- ✅ Track payments
- ✅ Generate reports
- ✅ Manage settings

## Development

### Run Development Server

```bash
npm run dev
```

### Build for Production

```bash
npm run build
npm run start
```

### Deploy to Vercel

```bash
vercel --prod
```

Or connect GitHub repo to Vercel for automatic deployments.

## Environment Variables

Required:
- `NEXT_PUBLIC_SUPABASE_URL` - Your Supabase project URL
- `NEXT_PUBLIC_SUPABASE_ANON_KEY` - Supabase anon key
- `SUPABASE_SERVICE_ROLE_KEY` - Supabase service role key (server-side only)

Optional:
- `NEXT_PUBLIC_APP_URL` - Your app URL for redirects

## Security

### Built-in Security
- Row Level Security (RLS) in database
- Server-side authentication checks
- Protected routes
- Admin role verification
- HTTPS only
- CORS configured
- XSS protection

### Best Practices
- Never expose Service Role Key in client code
- Always verify admin role on server side
- Validate all inputs
- Use parameterized queries (via Supabase)
- Log all admin actions

## Customization

### Branding
Update `app/layout.tsx`:
- App name
- Colors (in `tailwind.config.ts`)
- Logo (in `components/layout/Sidebar.tsx`)

### Adding New Pages
1. Create page in `app/(dashboard)/new-page/page.tsx`
2. Add route to `components/layout/Sidebar.tsx`
3. Implement page logic

### Adding Charts
Install Recharts:
```bash
npm install recharts
```

Import and use in analytics page:
```tsx
import { LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip } from 'recharts';
```

## Troubleshooting

### "Access Denied" Error
- Verify user has `super_admin` role
- Check user status is `active`
- Clear browser cache and login again

### Data Not Loading
- Check Supabase credentials in `.env.local`
- Verify RLS policies allow admin access
- Check browser console for errors

### Build Errors
- Run `npm install` to ensure all dependencies are installed
- Check TypeScript errors: `npm run lint`
- Verify all imports are correct

## Support

For issues:
- Check Next.js docs: https://nextjs.org/docs
- Supabase docs: https://supabase.com/docs
- Main project README: ../README.md

## License

Private - All rights reserved
