import { createServerClient } from '@/lib/supabase/client';
import { formatDistanceToNow } from 'date-fns';
import ApproveRejectButtons from '@/components/vendors/ApproveRejectButtons';

export default async function RequestsPage() {
  const supabase = createServerClient();

  const { data: requests } = await supabase
    .from('vendor_upgrade_requests')
    .select('*, users(*)')
    .eq('status', 'pending')
    .order('created_at', { ascending: false });

  return (
    <div className="space-y-6 p-6">
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-3xl font-bold">Vendor Upgrade Requests</h1>
          <p className="text-gray-600 mt-1">Review and approve vendor applications</p>
        </div>
        <div className="text-right">
          <p className="text-2xl font-bold text-yellow-600">{requests?.length || 0}</p>
          <p className="text-sm text-gray-500">Pending</p>
        </div>
      </div>

      {requests && requests.length > 0 ? (
        <div className="space-y-4">
          {requests.map((request: any) => (
            <div key={request.id} className="bg-white shadow rounded-lg p-6">
              <div className="flex justify-between items-start">
                <div className="flex-1">
                  <div className="flex items-start justify-between mb-3">
                    <div>
                      <h3 className="text-xl font-bold">{request.business_name}</h3>
                      <p className="text-sm text-gray-600 mt-1">
                        {request.users?.owner_name || 'Unknown User'} • {request.users?.phone}
                      </p>
                    </div>
                    <span className="px-3 py-1 bg-yellow-100 text-yellow-800 rounded-full text-sm font-semibold">
                      Pending Review
                    </span>
                  </div>

                  <div className="grid grid-cols-2 gap-4 mt-4">
                    <div>
                      <p className="text-xs text-gray-500 uppercase">Business Type</p>
                      <p className="text-sm font-medium">{request.business_type || 'Not specified'}</p>
                    </div>
                    <div>
                      <p className="text-xs text-gray-500 uppercase">GSTIN</p>
                      <p className="text-sm font-medium font-mono">{request.gstin || 'Not provided'}</p>
                    </div>
                    <div className="col-span-2">
                      <p className="text-xs text-gray-500 uppercase">Address</p>
                      <p className="text-sm font-medium">{request.address || 'Not provided'}</p>
                    </div>
                  </div>

                  {request.notes && (
                    <div className="mt-4 p-3 bg-blue-50 border border-blue-200 rounded">
                      <p className="text-xs text-blue-600 uppercase mb-1">About Business</p>
                      <p className="text-sm text-blue-900">{request.notes}</p>
                    </div>
                  )}

                  {request.proof_url && (
                    <div className="mt-3">
                      <a
                        href={request.proof_url}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="text-sm text-green-600 hover:text-green-700 underline"
                      >
                        📎 View Business Proof
                      </a>
                    </div>
                  )}

                  <p className="text-xs text-gray-400 mt-4">
                    Submitted {formatDistanceToNow(new Date(request.created_at), { addSuffix: true })}
                  </p>
                </div>

                <div className="ml-6">
                  <ApproveRejectButtons request={request} />
                </div>
              </div>
            </div>
          ))}
        </div>
      ) : (
        <div className="bg-white shadow rounded-lg p-12 text-center">
          <div className="text-6xl mb-4">✅</div>
          <p className="text-gray-500 text-lg font-medium">No pending requests</p>
          <p className="text-gray-400 text-sm mt-2">All vendor upgrade requests have been processed</p>
        </div>
      )}
    </div>
  );
}
