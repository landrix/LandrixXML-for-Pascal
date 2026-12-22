<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- XHTML5 in no namespace: white space before the first element dropped,
     the document type after a comment with the name as written, <br/>
     for a void element by its name as written (BR is none), the content
     type in a head in no namespace replacing the one there -->
<xsl:output method="xhtml" html-version="5.00" indent="no"/>
<xsl:template match="/">
  <xsl:text>  </xsl:text>
  <xsl:comment>c</xsl:comment>
  <xsl:text> </xsl:text>
  <HtMl><head><meta http-equiv="content-type" content="x"/><title/></head>
  <body><br/><BR/><p/><foo/></body></HtMl>
</xsl:template>
</xsl:stylesheet>
