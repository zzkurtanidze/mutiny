import QtQuick

// Rows made from a list that the system keeps re-sending. A row stays the same
// row as long as its key is in the list, so a selection or a drag survives.
// The delegate takes "required property string k" and reads byKey[k].
Repeater {
  id: rows
  property var list: []
  property string key: "name"
  property var byKey: ({})
  model: ListModel { id: keys }
  onListChanged: sync()
  Component.onCompleted: sync()

  function sync() {
    var map = {}, want = [], all = list || []
    for (var i = 0; i < all.length; i++) {
      var k = String(all[i][key])
      if (map[k] === undefined) { map[k] = all[i]; want.push(k) }
    }
    byKey = map
    for (var j = keys.count - 1; j >= 0; j--) if (map[keys.get(j).k] === undefined) keys.remove(j)
    for (var n = 0; n < want.length; n++) {
      if (n < keys.count && keys.get(n).k === want[n]) continue
      var at = -1
      for (var m = n + 1; m < keys.count; m++) if (keys.get(m).k === want[n]) { at = m; break }
      if (at >= 0) keys.move(at, n, 1)
      else keys.insert(n, { k: want[n] })
    }
  }
}
