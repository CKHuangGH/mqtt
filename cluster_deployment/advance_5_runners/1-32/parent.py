import enoslib as en
from datetime import datetime
from pathlib import Path

# === Grid'5000 reservation settings ===
site = "rennes"
clusters = "paradoxe"
first, last = 1, 32
groups = 12
parent_walltime = "13:59:00"
today = datetime.now().strftime("%Y-%m-%d")
reservation_time = today + " 19:00:00"
name_job = f"mqtt-parent-{first}-{last}-{today}"
pool = [f"{clusters}-{i}.{site}.grid5000.fr" for i in range(first, last + 1)]

settings = {
    "job_type": ["container", "noop"],
    "job_name": name_job,
    "walltime": parent_walltime,
    "reservation": reservation_time,
}

prod_network = en.G5kNetworkConf(type="prod", roles=["my_network"], site=site)
conf = (
    en.G5kConf.from_settings(**settings)
    .add_network_conf(prod_network)
    .add_machine(roles=["parent"], servers=pool, nodes=groups * 2, primary_network=prod_network)
)
for i in range(1, groups + 1):
    conf.add_network(
        id=f"subnet{i}", type="slash_22", roles=[f"subnet{i}"], site=site
    )

provider = en.G5k(conf.finalize())
provider.async_init()

# === Save Parent Job ID automatically for the group scripts ===
parent_id = str(provider.jobs[0].uid)
Path(__file__).resolve().with_name("parent_job_id").write_text(parent_id + "\n")

print("Reservation name:", name_job)
print("Requested start:", reservation_time)
print("Parent Job ID:", parent_id)
