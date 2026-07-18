'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import SuspendVendorDialog from './suspend-vendor-dialog';

interface SuspendVendorButtonProps {
  vendor: any;
}

export default function SuspendVendorButton({ vendor }: SuspendVendorButtonProps) {
  const [showDialog, setShowDialog] = useState(false);
  const router = useRouter();

  const handleSuccess = () => {
    router.refresh();
  };

  return (
    <>
      <button
        onClick={() => setShowDialog(true)}
        className="px-4 py-2 bg-red-600 text-white rounded-lg hover:bg-red-700"
      >
        Suspend Vendor
      </button>

      {showDialog && (
        <SuspendVendorDialog
          vendor={vendor}
          onClose={() => setShowDialog(false)}
          onSuccess={handleSuccess}
        />
      )}
    </>
  );
}
