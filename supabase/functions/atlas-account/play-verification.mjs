export function testPlayPurchase(order, sku, accountId) {
  const quantity=order?.quantity??1;
  return order?.purchaseType===0 && order.purchaseState===0 &&
    order.obfuscatedExternalAccountId===accountId && (!order.productId || order.productId===sku) &&
    ['atlas_stone_1','atlas_stone_3','atlas_stone_5'].includes(sku) &&
    Number.isSafeInteger(quantity) && quantity>0 && quantity<=1000;
}
