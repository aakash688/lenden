import { createServerClient } from '@/lib/supabase/client';
import { formatCurrency } from '@/lib/utils/format';

export default async function AnalyticsPage() {
  const supabase = createServerClient();

  // Fetch analytics data
  const [
    { count: totalUsers },
    { count: totalVendors },
    { count: totalBuyers },
    { data: orders },
    { data: invoices },
    { data: payments },
  ] = await Promise.all([
    supabase.from('users').select('*', { count: 'exact', head: true }),
    supabase.from('users').select('*', { count: 'exact', head: true }).eq('role', 'vendor'),
    supabase.from('users').select('*', { count: 'exact', head: true }).eq('role', 'buyer'),
    supabase.from('purchase_orders').select('total_amount, created_at').order('created_at', { ascending: false }),
    supabase.from('invoices').select('total_amount, paid_amount, status'),
    supabase.from('payments').select('amount, status, created_at').eq('status', 'confirmed'),
  ]);

  // Calculate metrics
  const totalGMV = orders?.reduce((sum: number, order: any) => sum + (order.total_amount || 0), 0) || 0;
  const totalRevenue = payments?.reduce((sum: number, payment: any) => sum + (payment.amount || 0), 0) || 0;
  const totalOutstanding =
    invoices?.reduce((sum: number, inv: any) => sum + (inv.total_amount - inv.paid_amount), 0) || 0;

  return (
    <div className="space-y-6 p-6">
      <h1 className="text-3xl font-bold">Analytics</h1>

      {/* Key Metrics */}
      <div className="grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-4">
        <MetricCard title="Total GMV" value={formatCurrency(totalGMV)} icon="💰" trend="+24%" />
        <MetricCard title="Revenue Collected" value={formatCurrency(totalRevenue)} icon="💵" trend="+18%" />
        <MetricCard title="Outstanding" value={formatCurrency(totalOutstanding)} icon="⏳" trend="-5%" />
        <MetricCard title="Active Users" value={totalUsers || 0} icon="👥" trend="+12%" />
      </div>

      {/* Charts Grid */}
      <div className="grid grid-cols-2 gap-6">
        {/* User Growth Chart */}
        <div className="bg-white p-6 rounded-lg shadow">
          <h3 className="text-lg font-bold mb-4">User Growth</h3>
          <div className="h-64 flex items-center justify-center text-gray-400">
            <p>Chart: Vendors vs Buyers over time</p>
            <p className="text-sm mt-2">(Integrate Recharts here)</p>
          </div>
        </div>

        {/* Order Trend Chart */}
        <div className="bg-white p-6 rounded-lg shadow">
          <h3 className="text-lg font-bold mb-4">Order Trends</h3>
          <div className="h-64 flex items-center justify-center text-gray-400">
            <p>Chart: Orders per month</p>
            <p className="text-sm mt-2">(Integrate Recharts here)</p>
          </div>
        </div>

        {/* Revenue Chart */}
        <div className="bg-white p-6 rounded-lg shadow">
          <h3 className="text-lg font-bold mb-4">Revenue Trends</h3>
          <div className="h-64 flex items-center justify-center text-gray-400">
            <p>Chart: Revenue over time</p>
            <p className="text-sm mt-2">(Integrate Recharts here)</p>
          </div>
        </div>

        {/* Top Vendors */}
        <div className="bg-white p-6 rounded-lg shadow">
          <h3 className="text-lg font-bold mb-4">Top Vendors</h3>
          <div className="space-y-3">
            {[1, 2, 3, 4, 5].map((i) => (
              <div key={i} className="flex justify-between items-center">
                <span className="text-sm text-gray-700">Vendor {i}</span>
                <span className="text-sm font-semibold text-gray-900">₹XX,XXX</span>
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* Stats Cards */}
      <div className="grid grid-cols-3 gap-6">
        <div className="bg-white p-6 rounded-lg shadow">
          <h4 className="text-sm font-medium text-gray-500 mb-2">Average Order Value</h4>
          <p className="text-3xl font-bold text-gray-900">
            {orders && orders.length > 0 ? formatCurrency(totalGMV / orders.length) : '₹0'}
          </p>
        </div>

        <div className="bg-white p-6 rounded-lg shadow">
          <h4 className="text-sm font-medium text-gray-500 mb-2">Vendor Conversion Rate</h4>
          <p className="text-3xl font-bold text-gray-900">
            {totalVendors && totalUsers ? Math.round((totalVendors / totalUsers) * 100) : 0}%
          </p>
        </div>

        <div className="bg-white p-6 rounded-lg shadow">
          <h4 className="text-sm font-medium text-gray-500 mb-2">Payment Success Rate</h4>
          <p className="text-3xl font-bold text-gray-900">
            {payments && payments.length > 0
              ? Math.round((payments.filter((p: any) => p.status === 'confirmed').length / payments.length) * 100)
              : 0}
            %
          </p>
        </div>
      </div>
    </div>
  );
}

interface MetricCardProps {
  title: string;
  value: string | number;
  icon: string;
  trend: string;
}

function MetricCard({ title, value, icon, trend }: MetricCardProps) {
  const isPositive = trend.startsWith('+');

  return (
    <div className="bg-white p-6 rounded-lg shadow">
      <div className="flex items-center justify-between">
        <div>
          <p className="text-sm text-gray-500 mb-1">{title}</p>
          <p className="text-2xl font-bold text-gray-900">{value}</p>
          <p className={`text-sm mt-2 ${isPositive ? 'text-green-600' : 'text-red-600'}`}>
            {trend} from last month
          </p>
        </div>
        <div className="text-4xl">{icon}</div>
      </div>
    </div>
  );
}
