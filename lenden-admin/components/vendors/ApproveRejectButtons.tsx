'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { createClient } from '@/lib/supabase/client';

interface ApproveRejectButtonsProps {
  request: any;
}

export default function ApproveRejectButtons({ request }: ApproveRejectButtonsProps) {
  const [loading, setLoading] = useState(false);
  const router = useRouter();

  const handleApprove = async () => {
    if (!confirm(`Approve vendor upgrade for ${request.business_name}?`)) return;

    setLoading(true);

    try {
      const supabase = createClient();

      // Update user role to vendor
      await supabase
        .from('users')
        .update({ role: 'vendor', status: 'active' })
        .eq('id', request.user_id);

      // Update request status
      await supabase
        .from('vendor_upgrade_requests')
        .update({
          status: 'approved',
          reviewed_at: new Date().toISOString(),
        })
        .eq('id', request.id);

      // Send notification
      await supabase.from('notifications').insert({
        user_id: request.user_id,
        title: '🎉 Vendor Account Approved!',
        body: `Congratulations! Your vendor account for ${request.business_name} has been approved. You can now start adding your catalog.`,
        type: 'vendor_approved',
      });

      // TODO: Send SMS via Edge Function

      alert('Vendor approved successfully!');
      router.refresh();
    } catch (error: any) {
      alert('Failed to approve vendor: ' + error.message);
    } finally {
      setLoading(false);
    }
  };

  const handleReject = async () => {
    const reason = prompt('Enter reason for rejection:');
    if (!reason) return;

    setLoading(true);

    try {
      const supabase = createClient();

      // Update request status
      await supabase
        .from('vendor_upgrade_requests')
        .update({
          status: 'rejected',
          rejection_reason: reason,
          reviewed_at: new Date().toISOString(),
        })
        .eq('id', request.id);

      // Send notification
      await supabase.from('notifications').insert({
        user_id: request.user_id,
        title: 'Vendor Request Not Approved',
        body: `Your vendor upgrade request was not approved. Reason: ${reason}`,
        type: 'vendor_rejected',
      });

      alert('Vendor request rejected');
      router.refresh();
    } catch (error: any) {
      alert('Failed to reject vendor: ' + error.message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="flex flex-col gap-2">
      <button
        onClick={handleApprove}
        disabled={loading}
        className="bg-green-600 text-white px-4 py-2 rounded hover:bg-green-700 disabled:bg-gray-400"
      >
        {loading ? '...' : '✅ Approve'}
      </button>
      <button
        onClick={handleReject}
        disabled={loading}
        className="bg-red-600 text-white px-4 py-2 rounded hover:bg-red-700 disabled:bg-gray-400"
      >
        {loading ? '...' : '❌ Reject'}
      </button>
    </div>
  );
}
