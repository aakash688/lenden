'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { createClient } from '@/lib/supabase/client';

interface ActivateVendorButtonProps {
  vendor: any;
}

export default function ActivateVendorButton({ vendor }: ActivateVendorButtonProps) {
  const [loading, setLoading] = useState(false);
  const router = useRouter();

  const handleActivate = async () => {
    const confirmed = confirm(`Reactivate ${vendor.business_name || vendor.owner_name}?`);
    if (!confirmed) return;

    setLoading(true);

    try {
      const supabase = createClient();

      // Update vendor status
      await supabase.from('users').update({ status: 'active' }).eq('id', vendor.id);

      // Send notification
      await supabase.from('notifications').insert({
        user_id: vendor.id,
        title: 'Account Reactivated',
        body: 'Your LenDen account has been reactivated. You can now use all features.',
        type: 'account_reactivated',
      });

      alert('Vendor activated successfully!');
      router.refresh();
    } catch (error: any) {
      alert('Failed to activate vendor: ' + error.message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <button
      onClick={handleActivate}
      disabled={loading}
      className="px-4 py-2 bg-green-600 text-white rounded-lg hover:bg-green-700 disabled:bg-gray-400"
    >
      {loading ? 'Activating...' : 'Reactivate Vendor'}
    </button>
  );
}
