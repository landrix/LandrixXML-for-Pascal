<?xml version="1.0" encoding="UTF-8"?>
<!-- the adaptive output method with encoding us-ascii: a comment holding a character the encoding does not have (SERE0008 here, a Saxon difference). -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="adaptive" encoding="us-ascii"/>
  <xsl:template match="/">
    <xsl:comment>Non-ascii char &#xAA;</xsl:comment>
  </xsl:template>
</xsl:stylesheet>
