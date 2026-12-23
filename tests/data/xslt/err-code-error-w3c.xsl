<?xml version="1.0" encoding="UTF-8"?>
<!-- an error code in the namespace of the W3C codes: its local name -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <out><xsl:sequence select="error(QName('http://www.w3.org/2005/xqt-errors', 'e:FOAR0001'), 'x')"/></out>
  </xsl:template>
</xsl:stylesheet>
