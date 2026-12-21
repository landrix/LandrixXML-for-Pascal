<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:source-document of a document that does not exist: FODC0002 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:source-document href="_no-such-document.xml">
        <x/>
      </xsl:source-document>
    </out>
  </xsl:template>
</xsl:stylesheet>
