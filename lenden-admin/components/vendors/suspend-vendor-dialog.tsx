'use client';

import { useState } from 'react';
import { createClient } from '@/lib/supabase/client';

interface SuspendVendorDialogProps {
  vendor: any;
  onClose: () => void;
  onSuccess: () => void;
}

export default function SuspendVendorDialog({ vendor, onClose, onSuccess }: SuspendVendorDialogProps) {
  const [reason, setReason] = useState('payment_pending');
  const [message, setMessage] = useState('');
  const [gracePeriod, setGracePeriod] = useState(7);
  const [loading, setLoading] = useState(false);

  const handleSuspend = async () => {
    setLoading(true);

    try {
      const supabase = createClient();

      // Update vendor status
      await supabase.from('users').update({ status: 'suspended' }).eq('id', vendor.id);

      // Send notification
      await supabase.from('notifications').insert({
        user_id: vendor.id,
        title: 'Account Suspended',
        body: message,
        type: 'account_suspended',
      });

      // TODO: Send FCM push notification via Edge Function
      // await supabase.functions.invoke('send-push-notification', {
      //   body: { userId: vendor.id, title: 'Account Suspended', body: message },
      // });

      onSuccess();
      onClose();
    } catch (error: any) {
      alert('Failed to suspend vendor: ' + error.message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50">
      <div className="bg-white p-6 rounded-lg w-96 max-w-full space-y-4">
        <h2 className="text-xl font-bold">Suspend Vendor Account</h2>

        <div>
          <label className="block text-sm font-medium text-gray-700 mb-2">Reason</label>
          <select
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            className="w-full px-3 py-2 border border-gray-300 rounded-lg"
          >
            <option value="payment_pending">Payment Pending</option>
            <option value="policy_violation">Policy Violation</option>
            <option value="temporary_hold">Temporary Hold</option>
            <option value="other">Other</option>
          </select>
        </div>

        <div>
          <label className="block text-sm font-medium text-gray-700 mb-2">
            Message to Vendor
          </label>
          <textarea
            value={message}
            onChange={(e) => setMessage(e.target.value)}
            placeholder="Your subscription payment is pending..."
            rows={3}
            className="w-full px-3 py-2 border border-gray-300 rounded-lg"
          />
        </div>

        <div>
          <label className="block text-sm font-medium text-gray-700 mb-2">
            Grace Period (days)
          </label>
          <input
            type="number"
            value={gracePeriod}
            onChange={(e) => setGracePeriod(Number(e.target.value))}
            className="w-full px-3 py-2 border border-gray-300 rounded-lg"
          />
        </div>

        <div className="flex gap-2 pt-4">
          <button
            onClick={onClose}
            disabled={loading}
            className="flex-1 px-4 py-2 border border-gray-300 rounded-lg hover:bg-gray-50"
          >
            Cancel
          </button>
          <button
            onClick={handleSuspend}
            disabled={loading}
            className="flex-1 px-4 py-2 bg-red-600 text-white rounded-lg hover:bg-red-700 disabled:bg-gray-400"
          >
            {loading ? 'Suspending...' : 'Suspend Account'}
          </button>
        </div>
      </div>
    </div>
  );
}
