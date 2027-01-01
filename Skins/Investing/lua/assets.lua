--- Assets shown by the skin, one per row and in this order.
-- The skin needs one row in `inc/rows.skin.inc` for each item.
--
--   `symbol`   - Symbol on the source of the asset.
--   `source`   - Where the quote comes from: `yahoo` (default) or `cnbc`.
--   `market`   - Symbol on TradingView, for the market status icon.
--   `ticker`   - First line of the row.
--   `name`     - Second line of the row.
--   `badge`    - Text of the square before the ticker.
--   `color`    - Color of the square and of the glow below it.
--   `currency` - Text before the price.
--   `decimals` - Decimal places of the price.
--
-- @module assets
-- @author F4Jonatas
-- @license GPL v2.0 License

return {
	{ symbol = '^BVSP',     market = 'BMFBOVESPA:IBOV',   ticker = 'IBOV',   name = 'Ibovespa',            badge = 'IB', color = '59,110,224',  currency = 'R$ ', decimals = 2 },
	{ symbol = 'EWZ',       market = 'AMEX:EWZ',          ticker = 'EWZ',    name = 'iShares MSCI Brazil', badge = 'EW', color = '32,150,90',   currency = '$',   decimals = 2 },
	{ symbol = 'ANT',       market = 'NASDAQ:ANT',        ticker = 'ANT',    name = 'Anthropic',           badge = 'AN', color = '204,120,92',  currency = '$',   decimals = 2 },
	{ symbol = 'ANTH34.SA', market = 'BMFBOVESPA:ANTH34', ticker = 'ANTH34', name = 'Anthropic BDR',       badge = 'AH', color = '168,96,74',   currency = 'R$ ', decimals = 2 },
	{ symbol = 'BRL=X',     market = 'FX_IDC:USDBRL',     ticker = 'USDBRL', name = 'Dollar in Reais',     badge = '$',  color = '60,160,70',   currency = 'R$ ', decimals = 4 },
	{ symbol = 'MXRF11.SA', market = 'BMFBOVESPA:MXRF11', ticker = 'MXRF11', name = 'Maxi Renda FII',      badge = 'MX', color = '140,85,220',  currency = 'R$ ', decimals = 2 },
	{ symbol = 'XPML11.SA', market = 'BMFBOVESPA:XPML11', ticker = 'XPML11', name = 'XP Malls FII',        badge = 'XP', color = '200,60,90',   currency = 'R$ ', decimals = 2 },
	{ symbol = 'KNCR11.SA', market = 'BMFBOVESPA:KNCR11', ticker = 'KNCR11', name = 'Kinea Rendimentos',   badge = 'KN', color = '20,140,160',  currency = 'R$ ', decimals = 2 },
	{ symbol = 'VALE3.SA',  market = 'BMFBOVESPA:VALE3',  ticker = 'VALE3',  name = 'Vale',                badge = 'VA', color = '0,140,130',   currency = 'R$ ', decimals = 2 },
	{ symbol = 'HGLG11.SA', market = 'BMFBOVESPA:HGLG11', ticker = 'HGLG11', name = 'Patria Log FII',      badge = 'HG', color = '190,110,50',  currency = 'R$ ', decimals = 2 },
	{ symbol = 'CPTS11.SA', market = 'BMFBOVESPA:CPTS11', ticker = 'CPTS11', name = 'Capitania FII',       badge = 'CP', color = '120,140,50',  currency = 'R$ ', decimals = 2 },
	{ symbol = 'BRLUSD=X',  market = 'FX_IDC:BRLUSD',     ticker = 'BRLUSD', name = 'Real in Dollars',     badge = 'R$', color = '190,140,20',  currency = '$',   decimals = 4 },
	{ symbol = 'BTC-USD',   market = 'BITSTAMP:BTCUSD',   ticker = 'BTCUSD', name = 'Bitcoin',             badge = '₿',  color = '232,138,26',  currency = '$',   decimals = 0 },
	{ symbol = 'PRIO3.SA',  market = 'BMFBOVESPA:PRIO3',  ticker = 'PRIO3',  name = 'Prio',                badge = 'PR', color = '40,130,200',  currency = 'R$ ', decimals = 2 },
	{ symbol = 'PETR4.SA',  market = 'BMFBOVESPA:PETR4',  ticker = 'PETR4',  name = 'Petrobras',           badge = 'PE', color = '0,128,80',    currency = 'R$ ', decimals = 2 },
	{ symbol = 'BT-A.L',    market = 'LSE:BT.A',          ticker = 'BT.A',   name = 'BT Group',            badge = 'BT', color = '90,70,200',   currency = 'GBp ', decimals = 2 },
	{ symbol = 'NOKIA.HE',  market = 'OMXHEX:NOKIA',      ticker = 'NOKIA',  name = 'Nokia',               badge = 'NK', color = '20,90,200',   currency = '€',    decimals = 3 }
}
