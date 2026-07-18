import { createServerClient } from '@/lib/supabase/client';

export default async function DashboardPage() {
  const supabase = createServerClient();

  // Fetch dashboard metrics
  const [
    { count: totalVendors },
    { count: totalBuyers },
    { count: activeVendors },
    { count: pendingRequests },
  ] = await Promise.all([
    supabase.from('users').select('*', { count: 'exact', head: true }).eq('role', 'vendor'),
    supabase.from('users').select('*', { count: 'exact', head: true }).eq('role', 'buyer'),
    supabase
      .from('users')
      .select('*', { count: 'exact', head: true })
      .eq('role', 'vendor')
      .eq('status', 'active'),
    supabase
      .from('vendor_upgrade_requests')
      .select('*', { count: 'exact', head: true })
      .eq('status', 'pending'),
  ]);

  // Get recent activity
  const { data: recentVendors } = await supabase
    .from('users')
    .select('*')
    .eq('role', 'vendor')
    .order('created_at', { ascending: false })
    .limit(5);

  return (
    <div className="space-y-6 p-6">
      <h1 className="text-3xl font-bold text-gray-900">Dashboard</h1>

      {/* Metrics Grid */}
      <div className="grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-4">
        <MetricCard
          title="Total Vendors"
          value={totalVendors || 0}
          icon="👥"
          change="+12%"
          changeType="positive"
        />
        <MetricCard
          title="Total Buyers"
          value={totalBuyers || 0}
          icon="🛒"
          change="+8%"
          changeType="positive"
        />
        <MetricCard
          title="Active Vendors"
          value={activeVendors || 0}
          icon="✅"
          change="-2%"
          changeType="negative"
        />
        <MetricCard
          title="Pending Requests"
          value={pendingRequests || 0}
          icon="⏳"
          change={pendingRequests ? 'Needs attention' : 'All clear'}
          changeType={pendingRequests ? 'neutral' : 'positive'}
        />
      </div>

      {/* Recent Vendors */}
      <div className="bg-white rounded-lg shadow p-6">
        <h2 className="text-xl font-bold mb-4">Recent Vendors</h2>
        {recentVendors && recentVendors.length > 0 ? (
          <div className="space-y-3">
            {recentVendors.map((vendor: any) => (
              <div key={vendor.id} className="flex items-center justify-between border-b pb-3">
                <div>
                  <p className="font-medium">{vendor.business_name || vendor.owner_name || 'Unnamed'}</p>
                  <p className="text-sm text-gray-500">{vendor.phone}</p>
                </div>
                <span
                  className={`px-3 py-1 rounded-full text-sm ${
                    vendor.status === 'active'
                      ? 'bg-green-100 text-green-800'
                      : vendor.status === 'suspended'
                      ? 'bg-red-100 text-red-800'
                      : 'bg-gray-100 text-gray-800'
                  }`}
                >
                  {vendor.status}
                </span>
              </div>
            ))}
          </div>
        ) : (
          <p className="text-gray-500">No vendors yet</p>
        )}
      </div>

      {/* Pending Upgrade Requests */}
      {pendingRequests && pendingRequests > 0 && (
        <div className="bg-yellow-50 border border-yellow-200 rounded-lg p-4">
          <div className="flex items-center">
            <span className="text-2xl mr-3">⚠️</span>
            <div>
              <p className="font-medium text-yellow-900">
                You have {pendingRequests} pending vendor upgrade request(s)
              </p>
              <a href="/requests" className="text-yellow-700 underline text-sm">
                Review requests →
              </a>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

interface MetricCardProps {
  title: string;
  value: number | string;
  icon: string;
  change?: string;
  changeType?: 'positive' | 'negative' | 'neutral';
}

function MetricCard({ title, value, icon, change, changeType = 'neutral' }: MetricCardProps) {
  const changeColor =
    changeType === 'positive'
      ? 'text-green-600'
      : changeType === 'negative'
      ? 'text-red-600'
      : 'text-gray-600';

  return (
    <div className="bg-white overflow-hidden shadow rounded-lg">
      <div className="p-5">
        <div className="flex items-center">
          <div className="flex-shrink-0">
            <span className="text-4xl">{icon}</span>
          </div>
          <div className="ml-5 w-0 flex-1">
            <dl>
              <dt className="text-sm font-medium text-gray-500 truncate">{title}</dt>
              <dd className="flex items-baseline">
                <div className="text-2xl font-semibold text-gray-900">{value}</div>
                {change && (
                  <div className={`ml-2 flex items-baseline text-sm font-semibold ${changeColor}`}>
                    {change}
                  </div>
                )}
              </dd>
            </dl>
          </div>
        </div>
      </div>
    </div>
  );
}
