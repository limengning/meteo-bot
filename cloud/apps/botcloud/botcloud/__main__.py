import uvicorn

from .config import config


def run() -> None:
    uvicorn.run("botcloud.main:app", host=config.host, port=config.port, workers=1)


if __name__ == "__main__":
    run()
