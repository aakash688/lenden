import { createServerClient } from '@/lib/supabase/client';

export default async function SettingsPage() {
  const supabase = createServerClient();

  const {
    data: { session },
  } = await supabase.auth.getSession();

  const { data: adminUser } = await supabase
    .from('users')
    .select('*')
    .eq('id', session?.user.id)
    .single();

  return (
    <div className="space-y-6 p-6 max-w-4xl">
      <div>
        <h1 className="text-3xl font-bold">Settings</h1>
        <p className="text-gray-600 mt-1">Manage your admin account and platform settings</p>
      </div>

      {/* Account Settings */}
      <div className="bg-white p-6 rounded-lg shadow">
        <h3 className="text-lg font-bold mb-4">Account Information</h3>
        <dl className="space-y-3">
          <div className="grid grid-cols-3">
            <dt className="text-sm text-gray-500">Name</dt>
            <dd className="col-span-2 text-sm font-medium text-gray-900">
              {adminUser?.owner_name || adminUser?.business_name || 'Admin'}
            </dd>
          </div>
          <div className="grid grid-cols-3">
            <dt className="text-sm text-gray-500">Phone</dt>
            <dd className="col-span-2 text-sm font-medium text-gray-900">{adminUser?.phone}</dd>
          </div>
          <div className="grid grid-cols-3">
            <dt className="text-sm text-gray-500">Email</dt>
            <dd className="col-span-2 text-sm font-medium text-gray-900">{adminUser?.email || 'Not set'}</dd>
          </div>
          <div className="grid grid-cols-3">
            <dt className="text-sm text-gray-500">Role</dt>
            <dd className="col-span-2">
              <span className="px-3 py-1 bg-purple-100 text-purple-800 rounded-full text-sm font-semibold">
                Super Admin
              </span>
            </dd>
          </div>
        </dl>
      </div>

      {/* Platform Settings */}
      <div className="bg-white p-6 rounded-lg shadow">
        <h3 className="text-lg font-bold mb-4">Platform Settings</h3>
        <div className="space-y-4">
          <div className="flex items-center justify-between p-4 border border-gray-200 rounded-lg">
            <div>
              <p className="font-medium">Auto-approve vendor requests</p>
              <p className="text-sm text-gray-500">Automatically approve vendor upgrade requests</p>
            </div>
            <label className="relative inline-flex items-center cursor-pointer">
              <input type="checkbox" className="sr-only peer" />
              <div className="w-11 h-6 bg-gray-200 peer-focus:outline-none peer-focus:ring-4 peer-focus:ring-green-300 rounded-full peer peer-checked:after:translate-x-full peer-checked:after:border-white after:content-[''] after:absolute after:top-[2px] after:left-[2px] after:bg-white after:border-gray-300 after:border after:rounded-full after:h-5 after:w-5 after:transition-all peer-checked:bg-green-600"></div>
            </label>
          </div>

          <div className="flex items-center justify-between p-4 border border-gray-200 rounded-lg">
            <div>
              <p className="font-medium">Email notifications</p>
              <p className="text-sm text-gray-500">Send email notifications for important events</p>
            </div>
            <label className="relative inline-flex items-center cursor-pointer">
              <input type="checkbox" className="sr-only peer" defaultChecked />
              <div className="w-11 h-6 bg-gray-200 peer-focus:outline-none peer-focus:ring-4 peer-focus:ring-green-300 rounded-full peer peer-checked:after:translate-x-full peer-checked:after:border-white after:content-[''] after:absolute after:top-[2px] after:left-[2px] after:bg-white after:border-gray-300 after:border after:rounded-full after:h-5 after:w-5 after:transition-all peer-checked:bg-green-600"></div>
            </label>
          </div>

          <div className="flex items-center justify-between p-4 border border-gray-200 rounded-lg">
            <div>
              <p className="font-medium">Push notifications</p>
              <p className="text-sm text-gray-500">Enable push notifications for mobile vendors</p>
            </div>
            <label className="relative inline-flex items-center cursor-pointer">
              <input type="checkbox" className="sr-only peer" defaultChecked />
              <div className="w-11 h-6 bg-gray-200 peer-focus:outline-none peer-focus:ring-4 peer-focus:ring-green-300 rounded-full peer peer-checked:after:translate-x-full peer-checked:after:border-white after:content-[''] after:absolute after:top-[2px] after:left-[2px] after:bg-white after:border-gray-300 after:border after:rounded-full after:h-5 after:w-5 after:transition-all peer-checked:bg-green-600"></div>
            </label>
          </div>
        </div>
      </div>

      {/* API Keys */}
      <div className="bg-white p-6 rounded-lg shadow">
        <h3 className="text-lg font-bold mb-4">API Configuration</h3>
        <div className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Supabase Project URL</label>
            <input
              type="text"
              readOnly
              value={process.env.NEXT_PUBLIC_SUPABASE_URL || 'Not configured'}
              className="w-full px-4 py-2 bg-gray-50 border border-gray-300 rounded-lg font-mono text-sm"
            />
          </div>
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Fast2SMS Status</label>
            <div className="flex items-center gap-2">
              <span className="px-3 py-1 bg-green-100 text-green-800 rounded-full text-sm">Configured</span>
              <span className="text-sm text-gray-500">API key set in Supabase secrets</span>
            </div>
          </div>
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-2">Firebase FCM Status</label>
            <div className="flex items-center gap-2">
              <span className="px-3 py-1 bg-green-100 text-green-800 rounded-full text-sm">Configured</span>
              <span className="text-sm text-gray-500">Server key set in Supabase secrets</span>
            </div>
          </div>
        </div>
      </div>

      {/* Danger Zone */}
      <div className="bg-white p-6 rounded-lg shadow border-2 border-red-200">
        <h3 className="text-lg font-bold mb-4 text-red-600">Danger Zone</h3>
        <div className="space-y-4">
          <div className="flex items-center justify-between p-4 border border-red-200 rounded-lg bg-red-50">
            <div>
              <p className="font-medium text-red-900">Clear all test data</p>
              <p className="text-sm text-red-700">Permanently delete all test users and orders</p>
            </div>
            <button className="px-4 py-2 bg-red-600 text-white rounded-lg hover:bg-red-700">
              Clear Data
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
