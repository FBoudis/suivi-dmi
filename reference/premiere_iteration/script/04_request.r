cora = getOracleConnection("cora")

pop_info.sql = loadSql('02_TRAVAIL/sql/pop_info.sql') 
pop_info = extractData(cora, pop_info.sql, ':IEP:', list(unique(data_omedit$IEP)))

currentDbDisconnect(cora)