<?xml version="1.0" encoding="UTF-8"?>
<!-- byte-order-mark with the html method and the encoding utf-8 in lower case: the mark -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="html" encoding=" utf-8 " byte-order-mark="yes"/>
  <xsl:template match="/"><html><body>Hello &#233;</body></html></xsl:template>
</xsl:stylesheet>
