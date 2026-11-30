herisson = getOracleConnection("herisson")

structure.sql = loadSql('02_TRAVAIL/sql/h_struct.sql')
structure = extractData(herisson, structure.sql)

currentDbDisconnect(herisson)

eds = getOracleConnection('eds')

doc_ids.sql = loadSql('02_TRAVAIL/sql/doc_ids.sql')
doc_ids = extractData(eds, doc_ids.sql)

doc.sql = loadSql('02_TRAVAIL/sql/doc.sql')
doc = extractData2(
  eds,
  doc.sql,
  ':ID_DOC:',
  list(doc_ids$ID_ENTREPOT),
  chunk_size = 100
)

currentDbDisconnect(eds)