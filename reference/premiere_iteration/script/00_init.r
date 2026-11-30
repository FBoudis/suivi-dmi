# Init Script

library(tidyverse)
library(writexl)
library(openxlsx)
library(openxlsx2)
library(furrr)
library(stringr)
library(stringi)


cores_physical <- parallel::detectCores(logical = FALSE)
cores_logical <- parallel::detectCores(logical = TRUE)
workers <- max(1, cores_logical - 2)
future::plan(future::multisession, workers = workers)


options(java.parameters = c(
  "-Doracle.net.ns.level=3",
  "-Doracle.jdbc.Trace=true"
  # si TCPS/SSL:
  # "-Djavax.net.debug=ssl,handshake"
))

source("D:/PackagesR/DBConnect2/main.r", encoding = "utf-8")
