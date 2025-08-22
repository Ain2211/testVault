# Hyperswap V3 Strategy Vault (Uniswap V3 style)

## Tính năng
- `deposit(usdt)` – nạp USDT
- `invest(params)` – swap 50% (5%→WHYPE, 45%→STABLE), giữ 50% USDT, add LP 2 pool (USDT/WHYPE và USDT/STABLE).
- `rebalance(user, params)` – chỉ `owner` hoặc `user` được quyền, đóng vị thế hiện tại, swap về USDT và đầu tư lại theo tham số mới.
- `withdraw()` – đóng vị thế, `collect`, swap toàn bộ về USDT trả cho user. Nếu mới chỉ deposit mà chưa invest thì trả lại credit USDT.

## Tham số `InvestParams`
- `feeWhype`, `feeStable` – fee tier v3 (vd: 500, 3000, 10000).
- `tickLower* / tickUpper*` – biên độ giá cho mỗi pool, do caller quyết định.
- `minWhypeOut`, `minStableOut` – anti-slippage cho swap.
- `amount0Min* / amount1Min*` – anti-slippage khi mint LP.
- `deadline`.

## Test
```bash
npm i
npx hardhat test
```

## Triển khai thật
- Thay `router` và `positionManager` bằng địa chỉ Hyperswap v3 (tương thích Uni v3).
- Chạy script deploy đơn giản:
```bash
npx hardhat run scripts/deploy.js
```
