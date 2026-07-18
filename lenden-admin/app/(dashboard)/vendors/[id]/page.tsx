import { createServerClient } from '@/lib/supabase/client';
import { formatCurrency, formatDate } from '@/lib/utils/format';
import { notFound } from 'next/navigation';
import SuspendVendorButton from '@/components/vendors/SuspendVendorButton';
import ActivateVendorButton from '@/components/vendors/ActivateVendorButton';

export default async function VendorDetailPage({ params }: { params: { id: string } }) {
  const supabase = createServerClient();

  // Fetch vendor details
  const { data: vendor } = await supabase
    .from('users')
    .select('*')
    .eq('id', params.id)
    .eq('role', 'vendor')
    .single();

  if (!vendor) {
    notFound();
  }

  // Fetch vendor statistics
  const [
    { count: totalOrders },
    { data: invoices },
    { count: totalCustomers },
    { count: totalItems },
  ] = await Promise.all([
    supabase.from('purchase_orders').select('*', { count: 'exact', head: true }).eq('vendor_id', params.id),
    supabase.from('invoices').select('total_amount, paid_amount, status').eq('vendor_id', params.id),
    supabase.from('purchase_orders').select('buyer_id', { count: 'exact', head: true }).eq('vendor_id', params.id),
    supabase.from('items').select('*', { count: 'exact', head: true }).eq('vendor_id', params.id),
  ]);

  const totalRevenue = invoices?.filter((inv: any) => inv.status === 'paid')
    .reduce((sum: number, inv: any) => sum + inv.total_amount, 0) || 0;
  const totalOutstanding = invoices?.reduce((sum: number, inv: any) => sum + (inv.total_amount - inv.paid_amount), 0) || 0;

  return (
    <div className="space-y-6 p-6">
      {/* Header */}
      <div className="flex justify-between items-start">
        <div>
          <h1 className="text-3xl font-bold">{vendor.business_name || vendor.owner_name || 'Vendor'}</h1>
          <p className="text-gray-600 mt-1">{vendor.phone}</p>
        </div>
        <div className="flex gap-2">
          {vendor.status === 'active' ? (
            <SuspendVendorButton vendor={vendor} />
          ) : vendor.status === 'suspended' ? (
            <ActivateVendorButton vendor={vendor} />
          ) : null}
          <button className="px-4 py-2 bg-gray-100 text-gray-700 rounded-lg hover:bg-gray-200">
            Edit Details
          </button>
        </div>
      </div>

      {/* Status Banner */}
      <div className={`p-4 rounded-lg ${
        vendor.status === 'active'
          ? 'bg-green-50 border border-green-200'
          : vendor.status === 'suspended'
          ? 'bg-red-50 border border-red-200'
          : 'bg-gray-50 border border-gray-200'
      }`}>
        <div className="flex items-center justify-between">
          <div>
            <p className="font-semibold text-lg capitalize">{vendor.status}</p>
            <p className="text-sm text-gray-600">Account status</p>
          </div>
          {vendor.status === 'suspended' && (
            <div className="text-right">
              <p className="text-sm text-red-600">⚠️ This vendor is currently suspended</p>
              <p className="text-xs text-gray-500">They cannot receive new orders or send quotes</p>
            </div>
          )}
        </div>
      </div>

      {/* Statistics Grid */}
      <div className="grid grid-cols-4 gap-4">
        <div className="bg-white p-6 rounded-lg shadow">
          <p className="text-sm text-gray-500">Total Orders</p>
          <p className="text-3xl font-bold mt-2">{totalOrders || 0}</p>
        </div>
        <div className="bg-white p-6 rounded-lg shadow">
          <p className="text-sm text-gray-500">Total Revenue</p>
          <p className="text-3xl font-bold mt-2 text-green-600">{formatCurrency(totalRevenue)}</p>
        </div>
        <div className="bg-white p-6 rounded-lg shadow">
          <p className="text-sm text-gray-500">Outstanding</p>
          <p className="text-3xl font-bold mt-2 text-orange-600">{formatCurrency(totalOutstanding)}</p>
        </div>
        <div className="bg-white p-6 rounded-lg shadow">
          <p className="text-sm text-gray-500">Total Customers</p>
          <p className="text-3xl font-bold mt-2">{totalCustomers || 0}</p>
        </div>
      </div>

      {/* Details Sections */}
      <div className="grid grid-cols-2 gap-6">
        {/* Business Information */}
        <div className="bg-white p-6 rounded-lg shadow">
          <h3 className="text-lg font-bold mb-4">Business Information</h3>
          <dl className="space-y-3">
            <div>
              <dt className="text-sm text-gray-500">Business Name</dt>
              <dd className="text-sm font-medium text-gray-900">{vendor.business_name || '-'}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Owner Name</dt>
              <dd className="text-sm font-medium text-gray-900">{vendor.owner_name || '-'}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Phone</dt>
              <dd className="text-sm font-medium text-gray-900">{vendor.phone}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Email</dt>
              <dd className="text-sm font-medium text-gray-900">{vendor.email || '-'}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">GSTIN</dt>
              <dd className="text-sm font-medium text-gray-900">{vendor.gstin || 'Not registered'}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Address</dt>
              <dd className="text-sm font-medium text-gray-900">
                {vendor.address ? (
                  <>
                    {vendor.address}
                    {vendor.city && `, ${vendor.city}`}
                    {vendor.state && `, ${vendor.state}`}
                  </>
                ) : (
                  '-'
                )}
              </dd>
            </div>
          </dl>
        </div>

        {/* Account Information */}
        <div className="bg-white p-6 rounded-lg shadow">
          <h3 className="text-lg font-bold mb-4">Account Information</h3>
          <dl className="space-y-3">
            <div>
              <dt className="text-sm text-gray-500">Vendor ID</dt>
              <dd className="text-sm font-mono text-gray-900">{vendor.id}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Joined Date</dt>
              <dd className="text-sm font-medium text-gray-900">{formatDate(vendor.created_at)}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Last Updated</dt>
              <dd className="text-sm font-medium text-gray-900">{formatDate(vendor.updated_at)}</dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Status</dt>
              <dd>
                <span className={`px-3 py-1 rounded-full text-sm font-semibold ${
                  vendor.status === 'active'
                    ? 'bg-green-100 text-green-800'
                    : vendor.status === 'suspended'
                    ? 'bg-red-100 text-red-800'
                    : 'bg-gray-100 text-gray-800'
                }`}>
                  {vendor.status}
                </span>
              </dd>
            </div>
            <div>
              <dt className="text-sm text-gray-500">Catalog Items</dt>
              <dd className="text-sm font-medium text-gray-900">{totalItems || 0} items</dd>
            </div>
          </dl>
        </div>
      </div>

      {/* Quick Actions */}
      <div className="bg-white p-6 rounded-lg shadow">
        <h3 className="text-lg font-bold mb-4">Quick Actions</h3>
        <div className="grid grid-cols-4 gap-4">
          <button className="px-4 py-3 border border-gray-300 rounded-lg hover:bg-gray-50 text-left">
            <p className="font-medium">View Catalog</p>
            <p className="text-xs text-gray-500 mt-1">{totalItems || 0} items</p>
          </button>
          <button className="px-4 py-3 border border-gray-300 rounded-lg hover:bg-gray-50 text-left">
            <p className="font-medium">View Orders</p>
            <p className="text-xs text-gray-500 mt-1">{totalOrders || 0} orders</p>
          </button>
          <button className="px-4 py-3 border border-gray-300 rounded-lg hover:bg-gray-50 text-left">
            <p className="font-medium">View Customers</p>
            <p className="text-xs text-gray-500 mt-1">{totalCustomers || 0} customers</p>
          </button>
          <button className="px-4 py-3 border border-gray-300 rounded-lg hover:bg-gray-50 text-left">
            <p className="font-medium">Send Notification</p>
            <p className="text-xs text-gray-500 mt-1">Push or SMS</p>
          </button>
        </div>
      </div>
    </div>
  );
}
