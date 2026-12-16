<?xml version="1.0" encoding="UTF-8"?>
<!-- method html: suppress-indentation without regard to case -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="html" indent="yes" suppress-indentation="DIV"/>
  <xsl:template match="/">
    <html><body><div><div><p>a</p></div><table><tr><td>x</td></tr></table></div><table><tr><td>y</td></tr></table></body></html>
  </xsl:template>
</xsl:stylesheet>
