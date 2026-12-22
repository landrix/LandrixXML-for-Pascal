<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: the result of the initial function made a tree
     (atomic values separated by a space, a document node's children);
     no source document. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:function name="f:mixed" visibility="public" as="item()*">
    <xsl:variable name="d"><d>doc</d></xsl:variable>
    <xsl:sequence select="1, 2, $d, 'three'"/>
    <e/>
  </xsl:function>
</xsl:stylesheet>
