<?xml version="1.0" encoding="UTF-8"?>
<!-- an error code in no namespace: Q{}local -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <out><xsl:sequence select="error(QName('', 'low'), 'x')"/></out>
  </xsl:template>
</xsl:stylesheet>
