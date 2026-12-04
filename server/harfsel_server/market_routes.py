def market_get(ctx, query, ip, valid_device):
    device = valid_device(query.get("deviceId", [""])[0])
    if device is None:
        return 400, {"status": "device"}
    if not ctx.market_read_limit.allow(device, ctx.clock() / 1000.0):
        return 429, {"status": "rate"}
    return 200, ctx.market.catalog_for(device)


def market_buy(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    item_id = body.get("itemId")
    if device is None or not isinstance(item_id, str) or not item_id or len(item_id) > 64:
        return 400, {"status": "bad"}
    if not ctx.market_write_limit.allow(device, ctx.clock() / 1000.0):
        return 429, {"reason": "rate"}
    return ctx.market.buy(device, item_id)


def market_equip(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    item_id = body.get("itemId")
    if device is None or not isinstance(item_id, str) or not item_id or len(item_id) > 64:
        return 400, {"status": "bad"}
    if not ctx.market_write_limit.allow(device, ctx.clock() / 1000.0):
        return 429, {"reason": "rate"}
    return ctx.market.equip(device, item_id)


GET_ROUTES = {"/v1/market": market_get}
POST_ROUTES = {"/v1/market/buy": market_buy, "/v1/market/equip": market_equip}
