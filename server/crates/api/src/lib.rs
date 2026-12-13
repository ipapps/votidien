//! HTTP layer and orchestration: the rules live in `domain`, the queries in `data`.

pub mod auth;
pub mod backoffice;
pub mod closing;
pub mod config;
mod erasure;
pub mod heartbeat;
pub mod limits;
pub mod publishing;
pub mod routes;
pub mod state;
#[cfg(test)]
mod testing;
pub mod voting;
pub mod web;
