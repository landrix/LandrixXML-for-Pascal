<?xml version="1.0" encoding="UTF-8"?>
<!-- an error code of its own: Q{uri}local -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <out><xsl:sequence select="error(QName('urn:my', 'my:ABCD1234'), 'x')"/></out>
  </xsl:template>
</xsl:stylesheet>
